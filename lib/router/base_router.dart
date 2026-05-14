import 'dart:convert';
import 'package:appapi/data/json_response.dart';
import 'package:appapi/data/pgsql_queries.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

abstract class BaseRouter {
  final Connection conn;
  final String tableName;

  BaseRouter({required this.conn, required this.tableName});

  Future<Result> insertQuery(Map<String, dynamic> data);
  Future<Result> updateQuery(String id, Map<String, dynamic> data);

  Router get router {
    final router = Router();

    router.get('/', (Request req) async {
      try {
        final result = await conn.execute('SELECT * FROM $tableName;');
        final items = result.map((row) => row.toColumnMap()).toList();
        return jsonOk(jsonEncode(items));
      } catch (e) {
        throw Exception(e.toString());
      }
    });
    // GET ALL

    // GET ONE
    router.get('/<id>', (Request req, String id) async {
      final result = await conn.execute(
        Sql.named('SELECT * FROM $tableName WHERE id = @id'),
        parameters: {'id': int.parse(id)},
      );
      if (result.isEmpty) return Response.notFound('Not found');
      return jsonOk(result.first.toColumnMap());
    });

    // DELETE
    router.delete('/<id>', (Request req, String id) {
      return deleteById(req: req, conn: conn, table: tableName, id: id);
    });

    // POST
    router.post('/', (Request req) async {
      final data = jsonDecode(await req.readAsString());
      final result = await insertQuery(data);
      return jsonOk(result.first.toColumnMap());
    });

    // PUT
    router.put('/<id>', (Request req, String id) async {
      final data = jsonDecode(await req.readAsString());
      final result = await updateQuery(id, data);
      if (result.isEmpty) return Response.notFound('Not found');
      return jsonOk(result.first.toColumnMap());
    });

    return router;
  }
}
