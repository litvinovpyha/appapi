import 'dart:convert';
import 'package:shelf/shelf.dart';

Response jsonOk(Object data) {
  return Response.ok(
    jsonEncode(data),
    headers: {'Content-Type': 'application/json'},
  );
}

Response jsonDeleted() {
  return Response.ok(
    jsonEncode({'message': 'Deleted'}),
    headers: {'content-type': 'application/json'},
  );
}