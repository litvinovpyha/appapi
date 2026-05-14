import 'package:appapi/core/env.dart';
import 'package:appapi/router/booking_router.dart';
import 'package:appapi/router/calculator_router.dart';
import 'package:appapi/router/client_router.dart';
import 'package:appapi/router/field_router.dart';
import 'package:appapi/router/user_service_router.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_cors_headers/shelf_cors_headers.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:jose/jose.dart';

final host = getEnv('DB_HOST');
final db = getEnv('DB_NAME');
final user = getEnv('DB_USER');
final pw = getEnv('DB_PASSWORD');
void server() async {
  final authMiddleware = FirebaseAuthMiddleware(projectId: 'nikaeva-1');

  final conn = await Connection.open(
    Endpoint(host: host, database: db, username: user, password: pw),
    settings: ConnectionSettings(sslMode: SslMode.disable),
  );
  final api = Router();
  api.mount('/api/clients', clientRouter(conn, 'clients').call);
  // api.mount('/api/calculators', calculatorRouter(conn, 'calculators').call);
  api.mount(
    '/api/user-services',
    userServiceRouter(conn, 'user_services').call,
  );
  api.mount('/api/booking', bookingRouter(conn, 'bookings').call);
  api.mount('/api/calculators', calculatorRouter(conn, 'calculators').call);
  api.mount('/api/fields', fieldRouter(conn, 'fields').call);

  final handler = Pipeline()
      .addMiddleware(corsHeaders())
      .addMiddleware(logRequests())
      .addMiddleware(authMiddleware.middleware)
      .addHandler(api.call);
  // на реальном устройстве
  // final server = await io.serve(handler, InternetAddress.anyIPv4, 8080);

  final server = await io.serve(handler, 'localhost', 8080);
  print('Server running on http://${server.address.host}:${server.port}');
}

class FirebaseAuthMiddleware {
  final String projectId;

  FirebaseAuthMiddleware({required this.projectId});

  // Middleware handler
  Middleware get middleware {
    return (Handler innerHandler) {
      return (Request request) async {
        final authHeader = request.headers['authorization'];
        if (authHeader == null || !authHeader.startsWith('Bearer ')) {
          return Response.forbidden(
            jsonEncode({'error': 'Missing token'}),
            headers: {'Content-Type': 'application/json'},
          );
        }

        final idToken = authHeader.substring(7);
        try {
          final decoded = await verifyFirebaseToken(idToken, projectId);
          // You can attach user info to request.context
          final updatedRequest = request.change(
            context: {'user': decoded, 'userId': decoded['uid']},
          );
          return await innerHandler(updatedRequest);
        } catch (e) {
          return Response.forbidden(
            jsonEncode({'error': 'Invalid token: $e'}),
            headers: {'Content-Type': 'application/json'},
          );
        }
      };
    };
  }

  Future<Map<String, dynamic>> verifyFirebaseToken(
    String idToken,
    String projectId,
  ) async {
    // Получаем X.509 сертификаты Firebase
    final resp = await http.get(
      Uri.parse(
        'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com',
      ),
    );
    if (resp.statusCode != 200) throw Exception('Не удалось получить ключи');

    final Map<String, String> keys = Map<String, String>.from(
      jsonDecode(resp.body),
    );

    // Создаём JsonWebKeyStore и добавляем все ключи
    final keyStore = JsonWebKeyStore();
    for (var entry in keys.entries) {
      keyStore.addKey(JsonWebKey.fromPem(entry.value, keyId: entry.key));
    }

    // Разбираем JWT
    final jws = JsonWebSignature.fromCompactSerialization(idToken);

    // Проверяем подпись через store и получаем payload
    final payload = await jws.getPayload(keyStore);

    // Достаём claims как Map
    final claims = Map<String, dynamic>.from(payload.jsonContent);

    // Проверяем Firebase claims
    if (claims['aud'] != projectId) throw Exception('Неверный audience');
    if (claims['iss'] != 'https://securetoken.google.com/$projectId')
      throw Exception('Неверный issuer');

    return claims;
  }
}
