import 'dart:convert';
import 'package:appapi/data/json_response.dart';
import 'package:appapi/data/pgsql_queries.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

Router fieldRouter(Connection conn, String table) {
  final router = Router();

  // GET ALL AND SEARCH
  router.get('/', (req) {
    return getAll(req: req, conn: conn, table: table, searchFields: ['title']);
  });

  // GET BY ID
  router.get('/<id>', (Request req, String id) async {
    return get(req, conn, table, id);
  });

  // CREATE
  router.post('/', (Request req) async {
    try {
      final data = jsonDecode(await req.readAsString());

      await conn.execute(
        Sql.named('''
      INSERT INTO fields (position, user_id, title, hint, ischecked)
SELECT
  COALESCE(MAX(position), 0) + 1,
  @userId,
  @title,
  @hint,
  @ischecked
FROM fields
WHERE user_id = @userId
        '''),
        parameters: {
          'userId': (req.context['user'] as Map)['user_id'],
          'title': data['title'],
          'hint': data['hint'],
          'ischecked': data['isChecked'],
        },
      );

      return jsonOk(201);
    } catch (e) {
      print(e);
      return Response.internalServerError(body: e.toString());
    }
  });

  // UPDATE
  router.patch('/<id>', (Request req, String id) async {
    try {
      final data = jsonDecode(await req.readAsString());

      final fields = <String, dynamic>{};

      if (data.containsKey('label')) fields['label'] = data['label'];
      if (data.containsKey('hintText')) fields['hintText'] = data['hintText'];
      if (data.containsKey('isChecked')) {
        fields['isChecked'] = data['isChecked'];
      }
      // обновить позицию
      if (fields.isEmpty) {
        return Response.badRequest(
          body: jsonEncode({'error': 'No fields to update'}),
        );
      }
      final setClause = fields.keys.map((k) => '$k = @$k').join(', ');

      final result = await conn.execute(
        Sql.named('''
        UPDATE clients SET 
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
        return Response.notFound(jsonEncode({'error': 'Client not found'}));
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
