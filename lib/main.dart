import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'core/theme/worker_theme.dart';
import 'core/widgets/account_more.dart';
import 'features/worker_auth/data/http_worker_auth_repository.dart';
import 'features/worker_auth/domain/worker_auth_repository.dart';
import 'features/worker_auth/presentation/splash_page.dart';
import 'features/worker_auth/presentation/worker_auth_controller.dart';
import 'features/worker_auth/presentation/worker_login_screen.dart';
import 'features/worker_monitoring/data/asset_worker_leakage_audio.dart';
import 'features/worker_monitoring/data/http_worker_monitoring_repository.dart';
import 'features/worker_monitoring/data/worker_alerts_hub.dart';
import 'features/worker_monitoring/domain/worker_monitoring_repository.dart';
import 'features/worker_monitoring/domain/worker_leakage_audio.dart';
import 'features/worker_monitoring/presentation/worker_monitoring_controller.dart';
import 'features/worker_monitoring/presentation/worker_monitoring_screen.dart';
import 'features/worker_reports/data/http_worker_report_repository.dart';
import 'features/worker_reports/domain/worker_report_repository.dart';
import 'features/worker_shifts/data/http_worker_shift_repository.dart';
import 'features/worker_shifts/domain/worker_shift_repository.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  final http = Dio(
    BaseOptions(
      baseUrl: const String.fromEnvironment(
        'API_BASE_URL',
        defaultValue:
            'https://project-backend-api-production-94da4e71.up.railway.app',
      ),
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Accept': 'application/json'},
    ),
  );
  const secureStorage = FlutterSecureStorage();
  final auth = HttpWorkerAuthRepository(http, secureStorage);
  final alertsHubUrl = Uri.parse(http.options.baseUrl).resolve('/hubs/alerts');

  runApp(
    ElectroLinkApp(
      auth: auth,
      monitoring: HttpWorkerMonitoringRepository(
        auth.authorizedGet,
        authorizedPost: (path) => auth.authorizedPost(path, null),
        authorizedDelete: auth.authorizedDelete,
        alertChanges: () =>
            WorkerAlertsHub(alertsHubUrl, auth.bindAccessToken()).watch(),
      ),
      reports: HttpWorkerReportRepository(auth.authorizedPost),
      createLeakageAudio: AssetWorkerLeakageAudio.new,
      shifts: (worker) => HttpWorkerShiftRepository(
        auth.bindAuthorizedPost(),
        secureStorage,
        get: auth.bindAuthorizedGet(),
        environment: http.options.baseUrl,
        workerId: worker.userId,
        storeId: worker.storeId,
      ),
    ),
  );
}

class ElectroLinkApp extends StatelessWidget {
  const ElectroLinkApp({
    super.key,
    required this.auth,
    required this.monitoring,
    required this.reports,
    required this.shifts,
    this.createLeakageAudio,
  });

  final WorkerAuthRepository auth;
  final WorkerMonitoringRepository monitoring;
  final WorkerReportRepository reports;
  final WorkerShiftRepository Function(WorkerSession worker) shifts;
  final WorkerLeakageAudio Function()? createLeakageAudio;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      lazy: false,
      create: (_) => WorkerAuthController(auth)..restore(),
      child: MaterialApp(
        title: 'ElectroLink · Operaciones',
        debugShowCheckedModeBanner: false,
        theme: WorkerTheme.light,
        home: SplashPage(
          destination: BlocBuilder<WorkerAuthController, WorkerAuthState>(
            builder: (context, state) {
              final session = state.session;
              if (session == null) return const WorkerLoginScreen();

              final dashboard = BlocProvider<WorkerMonitoringController>(
                create: (_) =>
                    WorkerMonitoringController(monitoring, session.storeId)
                      ..initialize(),
                child: _WorkerRoutes(
                  worker: session,
                  reports: reports,
                  shifts: shifts,
                  createLeakageAudio: createLeakageAudio,
                ),
              );
              return TweenAnimationBuilder<double>(
                key: ObjectKey(session),
                tween: Tween(
                  begin: state.signedInInteractively ? 0 : 1,
                  end: 1,
                ),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: dashboard,
                builder: (context, progress, child) => Opacity(
                  opacity: 0.84 + 0.16 * progress,
                  child: Transform.translate(
                    offset: Offset(0, 12 * (1 - progress)),
                    child: child,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _WorkerRoutes extends StatefulWidget {
  const _WorkerRoutes({
    required this.worker,
    required this.reports,
    required this.shifts,
    required this.createLeakageAudio,
  });

  final WorkerSession worker;
  final WorkerReportRepository reports;
  final WorkerShiftRepository Function(WorkerSession worker) shifts;
  final WorkerLeakageAudio Function()? createLeakageAudio;

  @override
  State<_WorkerRoutes> createState() => _WorkerRoutesState();
}

class _WorkerRoutesState extends State<_WorkerRoutes> {
  final _navigator = GlobalKey<NavigatorState>();
  final _dashboard = GlobalKey<WorkerMonitoringScreenState>();
  late final _shifts = widget.shifts(widget.worker);

  @override
  Widget build(BuildContext context) {
    final auth = context.read<WorkerAuthController>();
    return NavigatorPopHandler<Object?>(
      onPopWithResult: (_) => _navigator.currentState?.maybePop(),
      child: RepositoryProvider<WorkerReportRepository>.value(
        value: widget.reports,
        child: AccountMoreScope(
          open: () => _dashboard.currentState?.openMore(),
          child: Navigator(
            key: _navigator,
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => WorkerMonitoringScreen(
                key: _dashboard,
                workerName: widget.worker.fullName,
                reports: widget.reports,
                shifts: _shifts,
                createLeakageAudio: widget.createLeakageAudio,
                onSignOut: auth.signOut,
                onSessionEnded: (failure) => auth.signOut(reason: failure),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
