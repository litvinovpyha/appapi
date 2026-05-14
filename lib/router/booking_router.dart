import 'dart:convert';
import 'package:appapi/data/json_response.dart';
import 'package:appapi/data/pgsql_queries.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

Router bookingRouter(Connection conn, String table) {
  final router = Router();
  // GET ALL AND SEARCH
  // здесь чуть другой запрос sql
  router.get('/', (Request req) async {
    try {
      final dateParam = req.url.queryParameters['date'];

      final DateTime date = (dateParam != null && dateParam.isNotEmpty)
          ? DateTime.parse(dateParam)
          : DateTime.now();
      final search = req.url.queryParameters['search'];

      String sql =
          '''
          SELECT
            b.*,
  c.name AS client_name,
  c.phone AS client_phone,
  ARRAY_AGG(s.name) AS services_names
          FROM $table b
          LEFT JOIN clients c ON c.id::text = b.client_id
          LEFT JOIN user_services s ON s.id::text  = ANY(b.service_ids)
          WHERE b.user_id = @user_id
          ''';

      final queryParams = {'user_id': (req.context['user'] as Map)['user_id']};

      if (search != null && search.trim().isNotEmpty) {
        sql += '''
              AND (
               c.name ILIKE @search
                  )
               ''';
        queryParams['search'] = '%$search%';
      }

      sql += ' AND DATE(b.booking_date) = @date';
      queryParams['date'] = date;

      sql += ' GROUP BY b.id, c.name, c.phone';

      final result = await conn.execute(
        Sql.named(sql),
        parameters: queryParams,
      );

      final list = result.map((row) {
        final map = row.toColumnMap();

        return map.map((key, value) {
          if (value is DateTime) {
            return MapEntry(key, value.toIso8601String());
          }
          return MapEntry(key, value);
        });
      }).toList();
      return jsonOk(list);
    } catch (e) {
      return Response.internalServerError(body: e.toString());
    }
  });

  // GET BY ID
  router.get('/<id>', (Request req, String id) async {
    try {
      // здесь для гет свой запрос.
      final result = await conn.execute(
        Sql.named('''
        SELECT
  b.*,
  c.name AS client_name,
  c.phone AS client_phone,
  ARRAY_AGG(s.name) AS services_names
        FROM $table b
        LEFT JOIN clients c ON c.id::text = b.client_id
        LEFT JOIN user_services s ON s.id::text = ANY(b.service_ids)
        WHERE b.id = @id AND b.user_id = @user_id
GROUP BY b.id, c.name, c.phone      '''),
        parameters: {
          'id': id,
          'user_id': (req.context['user'] as Map)['user_id'],
        },
      );

      if (result.isEmpty) {
        return Response.notFound('Not found');
      }

      final map = result.first.toColumnMap();

      final safeMap = map.map((key, value) {
        if (value is DateTime) {
          return MapEntry(key, value.toIso8601String());
        }
        return MapEntry(key, value);
      });

      return jsonOk(safeMap);
    } catch (e, stack) {
      print('ERROR: $e');
      print(stack);
      return Response.internalServerError(body: e.toString());
    }
  });

  // CREATE
  router.post('/', (Request req) async {
    try {
      final data = jsonDecode(await req.readAsString());
      final result = await conn.execute(
        Sql.named('''
    INSERT INTO $table (
      user_id,
      client_id,
      service_ids,
      booking_date,
      price,
      comment
    )
    VALUES (
      @user_id,
      @client_id,
      @service_ids,
      @booking_date,
      @price,
      @comment
    )
    RETURNING id
  '''),
        parameters: {
          'user_id': (req.context['user'] as Map)['user_id'],
          'client_id': data['clientId'],
          'service_ids': (data['serviceIds'] as List).cast<String>(),
          'booking_date': DateTime.parse(data['date']),
          'price': data['price'],
          'comment': data['comment'],
        },
      );
      return jsonOk(jsonEncode(result.first.toColumnMap()));
    } catch (e) {
      return Response.internalServerError(body: e.toString());
    }
  });

  // UPDATE
  router.patch('/<id>', (Request req, String id) async {
    try {
      final data = jsonDecode(await req.readAsString());

      final fields = <String, dynamic>{};

      // маппинг JSON -> DB
      if (data.containsKey('clientId')) {
        fields['client_id'] = data['clientId'];
      }

      if (data.containsKey('serviceIds')) {
        fields['service_ids'] = data['serviceIds'];
      }

      if (data.containsKey('date')) {
        fields['booking_date'] = DateTime.parse(data['date']);
      }

      if (data.containsKey('price')) {
        fields['price'] = data['price'];
      }

      if (data.containsKey('comment')) {
        fields['comment'] = data['comment'];
      }

      if (fields.isEmpty) {
        return Response.badRequest(
          body: jsonEncode({'error': 'No fields to update'}),
        );
      }

      final setClause = fields.keys.map((k) => '$k = @$k').join(', ');

      final result = await conn.execute(
        Sql.named('''
        UPDATE $table SET
          $setClause
        WHERE id = @id AND user_id = @userId
        RETURNING id
      '''),
        parameters: {
          'id': id,
          'userId': (req.context['user'] as Map)['user_id'],
          ...fields,
        },
      );

      if (result.isEmpty) {
        return Response.notFound(jsonEncode({'error': '$table not found'}));
      }
      return Response(204);
    } catch (e, stack) {
      print('ERROR: $e');
      print(stack);

      return Response.internalServerError(body: e.toString());
    }
  });

  // DELETE
  router.delete('/<id>', (Request req, String id) {
    return deleteById(req: req, conn: conn, table: table, id: id);
  });

  return router;
}
