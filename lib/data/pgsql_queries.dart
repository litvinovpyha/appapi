import 'dart:convert';

import 'package:appapi/data/json_response.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
Future<Map<String, dynamic>> get(
  Request req,
  Connection conn,
  String table,
  String id,
) async {
  final result = await conn.execute(
    Sql.named('SELECT * FROM $table WHERE id = @id AND user_id = @userId'),
    parameters: {'id': id, 'userId': (req.context['user'] as Map)['user_id']},
  );
  return result.map((row) => row.toColumnMap()).toList().first;
}

// DELETE
Future<Response> deleteById({
  required Request req,
  required Connection conn,
  required String table,
  required String id,
}) async {
  try {
    await conn.execute(
      Sql.named('DELETE FROM $table WHERE id = @id AND user_id = @userId'),
      parameters: {'id': id, 'userId': (req.context['user'] as Map)['user_id']},
    );

    return jsonDeleted();
  } catch (e) {
    return Response.internalServerError(body: e.toString());
  }
}

Future<Response> getAll({
  required Request req,
  required Connection conn,
  required String table,
  List<String> searchFields = const ['title'],
}) async {
  try {
    print('================ GET ALL START ================');
    print('TABLE: $table');
    print('HEADERS: ${req.headers}');
    print('QUERY PARAMS: ${req.url.queryParameters}');

    final user = req.context['user'];
    print('CONTEXT USER: $user');

    final userId = (user as Map)['user_id'];
    print('USER ID: $userId');

    final search = req.url.queryParameters['search'];
    print('SEARCH: $search');

    String sql = 'SELECT * FROM $table WHERE user_id = @user_id';

    final queryParams = <String, dynamic>{
      'user_id': userId,
    };

    print('BASE SQL: $sql');
    print('BASE PARAMS: $queryParams');

    if (search != null && search.trim().isNotEmpty) {
      final conditions = searchFields
          .map((field) => '$field ILIKE @search')
          .join(' OR ');

      sql += ' AND ($conditions)';
      queryParams['search'] = '%$search%';

      print('SEARCH CONDITIONS: $conditions');
    }

    print('FINAL SQL: $sql');
    print('FINAL PARAMS: $queryParams');

    final result = await conn.execute(
      Sql.named(sql),
      parameters: queryParams,
    );

    print('RESULT LENGTH: ${result.length}');
    print('RAW RESULT: $result');

    final list = result.map((row) {
      final map = row.toColumnMap();

      print('ROW RAW MAP: $map');

      return map.map((key, value) {
        if (value is DateTime) {
          return MapEntry(key, value.toIso8601String());
        }
        return MapEntry(key, value);
      });
    }).toList();

    print('FINAL LIST: $list');
    print('================ GET ALL END ================');

    return Response.ok(
      jsonEncode(list),
      headers: {'Content-Type': 'application/json'},
    );
  } catch (e, stack) {
    print('!!!!!!!! ERROR IN GET ALL !!!!!!!!');
    print('ERROR: $e');
    print('STACK: $stack');

    return Response.internalServerError(
      body: e.toString(),
    );
  }
}
