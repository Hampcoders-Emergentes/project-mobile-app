import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app_electrolink/features/worker_monitoring/data/worker_alerts_hub.dart';
import 'package:mobile_app_electrolink/features/worker_monitoring/domain/worker_monitoring_repository.dart';

void main() {
  test(
    'SignalR delivers alert changes and uses the current token on reconnect',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final negotiated = <String?>[];
      final connected = <WebSocket>[];
      final socketTokens = <String?>[];

      server.listen((request) async {
        if (request.uri.path == '/hubs/alerts/negotiate') {
          negotiated.add(
            request.headers.value(HttpHeaders.authorizationHeader),
          );
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'negotiateVersion': 1,
              'connectionId': 'id-${negotiated.length}',
              'connectionToken': 'connection-${negotiated.length}',
              'availableTransports': [
                {
                  'transport': 'WebSockets',
                  'transferFormats': ['Text'],
                },
              ],
            }),
          );
          await request.response.close();
          return;
        }
        if (request.uri.path != '/hubs/alerts') {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
          return;
        }
        socketTokens.add(request.uri.queryParameters['access_token']);
        final socket = await WebSocketTransformer.upgrade(request);
        connected.add(socket);
        socket.listen((message) {
          if (message.toString().contains('"protocol":"json"')) {
            socket.add('{}\u001e');
          }
        });
      });

      var token = 'worker-first';
      final hub = WorkerAlertsHub(
        Uri.parse('http://127.0.0.1:${server.port}/hubs/alerts'),
        () async => token,
      );
      final changes = StreamIterator(hub.watch());
      addTearDown(changes.cancel);
      Future<bool> next() =>
          changes.moveNext().timeout(const Duration(seconds: 5));

      expect(await next(), isTrue);
      expect(
        (changes.current as WorkerAlertsConnectionChanged).connected,
        isTrue,
      );
      const alert = {
        'id': 'alert-1',
        'sequence': 10,
        'equipmentId': 'fryer',
        'anomalyType': 'CURRENT_LEAKAGE',
        'severity': 'CRITICAL',
        'status': 'OPEN',
        'isCriticalLeakage': true,
      };
      connected.last.add(
        '${jsonEncode({
          'type': 1,
          'target': 'ReceiveAlert',
          'arguments': [alert],
        })}\u001e',
      );
      expect(await next(), isTrue);
      expect((changes.current as WorkerAlertChanged).alert.sequence, 10);
      connected.last.add(
        '${jsonEncode({
          'type': 1,
          'target': 'ReceiveAlertUpdated',
          'arguments': [
            {...alert, 'sequence': 11, 'status': 'RESOLVED'},
          ],
        })}\u001e',
      );
      expect(await next(), isTrue);
      expect(
        (changes.current as WorkerAlertChanged).alert.status,
        AlertStatus.resolved,
      );

      token = 'worker-renewed';
      await connected.last.close();
      expect(await next(), isTrue);
      expect(
        (changes.current as WorkerAlertsConnectionChanged).connected,
        isFalse,
      );
      expect(await next(), isTrue);
      expect(
        (changes.current as WorkerAlertsConnectionChanged).connected,
        isTrue,
      );
      expect(negotiated, ['Bearer worker-first', 'Bearer worker-renewed']);
      expect(socketTokens, ['worker-first', 'worker-renewed']);
    },
  );
}
