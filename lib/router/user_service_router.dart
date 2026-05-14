import 'dart:convert';
import 'package:appapi/data/pgsql_queries.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

Router userServiceRouter(Connection conn, String table) {
  final router = Router();
  // GET AND SEARCH
  router.get('/', (req) {
    return getAll(req: req, conn: conn, table: table, searchFields: ['name']);
  });

  // GET BY ID
  router.get('/<id>', (Request req, String id) async {
    return get(req, conn, table, id);
  });

  // CREATE
  router.post('/', (Request req) async {
    try {
      final data = jsonDecode(await req.readAsString());

      final result = await conn.execute(
        Sql.named('''
        INSERT INTO $table (user_id, name)
        VALUES (@user_id, @name)
        RETURNING id
        '''),
        parameters: {
          'user_id': (req.context['user'] as Map)['user_id'],
          'name': data['name'],
        },
      );

      return Response.ok(jsonEncode(result.first.toColumnMap()));
    } catch (e) {
      return Response.internalServerError(body: e.toString());
    }
  });

  // UPDATE
  router.patch('/<id>', (Request req, String id) async {
    try {
      final data = jsonDecode(await req.readAsString());

      final fields = <String, dynamic>{};

      if (data.containsKey('name')) fields['name'] = data['name'];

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
      final row = result.first.toColumnMap();

      final safeRow = row.map((key, value) {
        if (value is DateTime) {
          return MapEntry(key, value.toIso8601String());
        }
        return MapEntry(key, value);
      });

      return Response.ok(jsonEncode(safeRow));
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
