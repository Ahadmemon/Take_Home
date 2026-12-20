import 'dart:async';

import 'package:flutter/material.dart';

import 'theme.dart';
import 'visits.dart';
import 'visits_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FieldbookApp());
}

class FieldbookApp extends StatefulWidget {
  const FieldbookApp({super.key});

  @override
  State<FieldbookApp> createState() => _FieldbookAppState();
}

class _FieldbookAppState extends State<FieldbookApp>
    with WidgetsBindingObserver {
  SqliteVisitStore? store;
  VisitController? controller;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(open());
  }

  Future<void> open() async {
    try {
      final openedStore = await SqliteVisitStore.open();
      if (!mounted) {
        await openedStore.db.close();
        return;
      }
      store = openedStore;
      final next = VisitController(
        openedStore,
        LocalVisitEndpoint(
          openedStore,
          fail: const bool.fromEnvironment('FAIL_SYNC'),
        ),
      );
      setState(() => controller = next);
      unawaited(next.start());
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && controller != null) {
      unawaited(controller!.refresh());
      unawaited(controller!.sync());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller?.dispose();
    if (store != null) {
      unawaited(store!.db.close());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Fieldbook',
      debugShowCheckedModeBanner: false,
      theme: buildFieldbookTheme(),
      home: controller != null
          ? VisitsPage(controller: controller!)
          : Scaffold(
              body: Center(
                child: failed
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Could not open local storage.'),
                          TextButton(
                            onPressed: () {
                              setState(() => failed = false);
                              unawaited(open());
                            },
                            child: const Text('Try again'),
                          ),
                        ],
                      )
                    : const CircularProgressIndicator(),
              ),
            ),
    );
  }
}
