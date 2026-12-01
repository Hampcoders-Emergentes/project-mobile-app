import 'dart:async';

import 'package:signalr_core/signalr_core.dart';

import '../../../core/network/api_payload.dart';
import '../domain/worker_monitoring_repository.dart';
import 'worker_alert_payload.dart';

final class WorkerAlertsHub {
  const WorkerAlertsHub(this._url, this._accessToken);

  final Uri _url;
  final Future<String> Function() _accessToken;

  Stream<WorkerAlertsEvent> watch() {
    final hub = HubConnectionBuilder()
        .withUrl(
          _url.toString(),
          HttpConnectionOptions(
            transport: HttpTransportType.webSockets,
            accessTokenFactory: _accessToken,
            withCredentials: false,
          ),
        )
        .withAutomaticReconnect()
        .build();

    late final StreamController<WorkerAlertsEvent> changes;
    Timer? retry;
    var cancelled = false;

    void notify(WorkerAlertsEvent event) {
      if (!cancelled) changes.add(event);
    }

    void alertChanged(List<Object?>? arguments) {
      try {
        final alert = workerAlertFromJson(apiObject(arguments?.firstOrNull));
        if (alert.id == null ||
            alert.sequence == null ||
            alert.status == null) {
          throw const FormatException('Unversioned alert event');
        }
        notify(WorkerAlertChanged(alert));
      } on FormatException {
        notify(const WorkerAlertsSnapshotRequested());
      }
    }

    Future<void> connect() async {
      if (cancelled) return;
      try {
        await hub.start();
        notify(const WorkerAlertsConnectionChanged(connected: true));
      } catch (_) {
        if (!cancelled) {
          notify(const WorkerAlertsConnectionChanged(connected: false));
          retry?.cancel();
          retry = Timer(const Duration(seconds: 15), connect);
        }
      }
    }

    hub.on('ReceiveAlert', alertChanged);
    hub.on('ReceiveAlertUpdated', alertChanged);
    hub.onreconnected(
      (_) => notify(const WorkerAlertsConnectionChanged(connected: true)),
    );
    hub.onreconnecting(
      (_) => notify(const WorkerAlertsConnectionChanged(connected: false)),
    );
    hub.onclose((_) {
      if (!cancelled) {
        notify(const WorkerAlertsConnectionChanged(connected: false));
        retry?.cancel();
        retry = Timer(const Duration(seconds: 15), connect);
      }
    });

    changes = StreamController<WorkerAlertsEvent>(
      onListen: () => unawaited(connect()),
      onCancel: () async {
        cancelled = true;
        retry?.cancel();
        await hub.stop();
      },
    );
    return changes.stream;
  }
}
