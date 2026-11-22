import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/app_store.dart';
import 'core/auto_capture_service.dart';
import 'core/biometric_service.dart';
import 'core/perf_metrics.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final bootWatch = Stopwatch()..start();
  final store = AppStore();
  await store.init();
  PerfMetrics.instance.initMs = bootWatch.elapsedMilliseconds;
  final autoCapture = AutoCaptureService(store);
  final biometric = BiometricService();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppStore>.value(value: store),
        ChangeNotifierProvider<AutoCaptureService>.value(value: autoCapture),
        Provider<BiometricService>.value(value: biometric),
      ],
      child: const LedgerApp(),
    ),
  );
  SchedulerBinding.instance.addPostFrameCallback((_) {
    PerfMetrics.instance.firstFrameMs = bootWatch.elapsedMilliseconds;
    debugPrint(
      '[perf] init=${PerfMetrics.instance.initMs}ms '
      'firstFrame=${PerfMetrics.instance.firstFrameMs}ms',
    );
  });
  unawaited(autoCapture.initialize());
}
