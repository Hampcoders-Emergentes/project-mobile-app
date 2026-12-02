import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/domain/app_failure.dart';
import '../domain/worker_alert_feed.dart';
import '../domain/worker_monitoring_repository.dart';
import '../domain/worker_telemetry_repository.dart';

typedef MonitoringResult<T> = ({T? data, AppFailure? failure});

enum WorkerLiveConnection { connecting, connected, disconnected }

typedef WorkerMonitoringState = ({
  MonitoringResult<StoreLayout> layout,
  MonitoringResult<ActiveWorkerAlerts> alerts,
  bool loading,
  WorkerLiveConnection? connection,
});

final class WorkerMonitoringController extends Cubit<WorkerMonitoringState> {
  WorkerMonitoringController(this._repository, this._storeId)
    : super((
        layout: (data: null, failure: null),
        alerts: (data: null, failure: null),
        loading: false,
        connection: null,
      ));

  final WorkerMonitoringRepository _repository;
  final String _storeId;

  String get storeId => _storeId;

  WorkerTelemetryRepository? get telemetry {
    final Object repository = _repository;
    return repository is WorkerTelemetryRepository ? repository : null;
  }

  final _alertFeed = WorkerAlertFeed();
  StreamSubscription<WorkerAlertsEvent>? _liveAlerts;
  Timer? _poll;
  Future<void>? _alertRead;
  bool _alertReadQueued = false;

  Future<void> initialize() {
    if (isClosed || _liveAlerts != null) return refresh();
    final changes = _repository.watchAlertChanges();
    if (changes != null) {
      _setConnection(WorkerLiveConnection.connecting);
      _liveAlerts = changes.listen(
        _handleLiveAlert,
        onDone: () {
          if (!isClosed) _setConnection(WorkerLiveConnection.disconnected);
        },
      );
      _poll = Timer.periodic(
        const Duration(seconds: 30),
        (_) => _refreshAlerts(),
      );
    }
    return refresh();
  }

  void _handleLiveAlert(WorkerAlertsEvent event) {
    if (isClosed) return;
    switch (event) {
      case WorkerAlertChanged(:final alert):
        final data = _alertFeed.apply(alert);
        if (data != null) _emitAlerts(data, state.alerts.failure);
      case WorkerAlertsSnapshotRequested():
        unawaited(_refreshAlerts(queueIfBusy: true));
      case WorkerAlertsConnectionChanged(:final connected):
        _setConnection(
          connected
              ? WorkerLiveConnection.connected
              : WorkerLiveConnection.disconnected,
        );
        if (connected) unawaited(_refreshAlerts(queueIfBusy: true));
    }
  }

  void _setConnection(WorkerLiveConnection connection) => emit((
    layout: state.layout,
    alerts: state.alerts,
    loading: state.loading,
    connection: connection,
  ));

  Future<WorkerAlertHistoryPage> loadAlertHistory(
    WorkerAlertHistoryFilter filter, {
    int page = 1,
  }) => _repository.loadAlertHistory(filter, page: page);

  Future<WorkerAlertArchiveOutcome> archiveAlert(String id) =>
      _repository.archiveAlert(id);

  Future<WorkerAlertArchiveOutcome> restoreAlert(String id) =>
      _repository.restoreAlert(id);

  Future<bool> acknowledgeAlert(String id) async {
    final acknowledged = await _repository.acknowledgeAlert(id);
    // Let earlier reads finish before asking for the post-confirmation snapshot.
    await _alertRead;
    await _refreshAlerts(queueIfBusy: true);
    return acknowledged;
  }

  Future<void> refresh() async {
    if (isClosed || state.loading) return;
    emit((
      layout: state.layout,
      alerts: state.alerts,
      loading: true,
      connection: state.connection,
    ));

    await Future.wait<void>([
      _load(() => _repository.loadLayout(_storeId), state.layout.data).then((
        result,
      ) {
        if (!isClosed) {
          emit((
            layout: result,
            alerts: state.alerts,
            loading: true,
            connection: state.connection,
          ));
        }
      }),
      _refreshAlerts(),
    ]);
    if (!isClosed) {
      emit((
        layout: state.layout,
        alerts: state.alerts,
        loading: false,
        connection: state.connection,
      ));
    }
  }

  Future<void> _refreshAlerts({bool queueIfBusy = false}) {
    if (isClosed) return Future.value();
    final pending = _alertRead;
    if (pending != null) {
      if (queueIfBusy) _alertReadQueued = true;
      return pending;
    }
    return _alertRead = _readAlerts().whenComplete(() {
      _alertRead = null;
      if (_alertReadQueued) {
        _alertReadQueued = false;
        unawaited(_refreshAlerts());
      }
    });
  }

  Future<void> _readAlerts() async {
    try {
      final snapshot = await _repository.loadActiveAlerts(_storeId);
      if (!isClosed) _emitAlerts(_alertFeed.replaceSnapshot(snapshot), null);
    } on AppFailure catch (failure) {
      if (!isClosed) _emitAlerts(state.alerts.data, failure);
    }
  }

  void _emitAlerts(ActiveWorkerAlerts? data, AppFailure? failure) => emit((
    layout: state.layout,
    alerts: (data: data, failure: failure),
    loading: state.loading,
    connection: state.connection,
  ));

  @override
  Future<void> close() async {
    _poll?.cancel();
    final closed = super.close();
    await _liveAlerts?.cancel();
    await closed;
  }

  Future<MonitoringResult<T>> _load<T>(
    Future<T> Function() load,
    T? previous,
  ) async {
    try {
      return (data: await load(), failure: null);
    } on AppFailure catch (failure) {
      return (data: previous, failure: failure);
    }
  }
}
