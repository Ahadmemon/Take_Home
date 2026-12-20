import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'visits.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FieldbookApp());
}

const ink = Color(0xff173330);
const forest = Color(0xff164b43);
const mint = Color(0xffbde8cf);
const paper = Color(0xfff5f4ee);
const muted = Color(0xff536860);
const line = Color(0xffdce2d9);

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
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: forest)
            .copyWith(primary: forest, surface: paper),
        scaffoldBackgroundColor: paper,
        textTheme: ThemeData.light().textTheme.apply(
          bodyColor: ink,
          displayColor: ink,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: line),
          ),
        ),
      ),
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

class PageWidth extends StatelessWidget {
  const PageWidth({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: child,
    ),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: forest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.storefront_outlined, color: mint, size: 23),
      ),
      const SizedBox(width: 10),
      const Text(
        'Fieldbook',
        style: TextStyle(
          fontSize: 23,
          fontWeight: FontWeight.w800,
          letterSpacing: -1,
        ),
      ),
      const Spacer(),
      const Text(
        'FIELD LOG',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.8,
          color: muted,
        ),
      ),
    ],
  );
}

class VisitsPage extends StatelessWidget {
  const VisitsPage({super.key, required this.controller});
  final VisitController controller;

  Future<void> addVisit(BuildContext context) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => LogVisitPage(controller: controller)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Scaffold(
        body: SafeArea(
          child: PageWidth(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
              children: [
                const Brand(),
                const SizedBox(height: 24),
                DayPanel(count: controller.visits.length),
                const SizedBox(height: 18),
                SyncStrip(controller: controller),
                if (controller.error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    controller.error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                  TextButton(
                    onPressed: controller.refresh,
                    child: const Text('Reload'),
                  ),
                ],
                const SizedBox(height: 28),
                Row(
                  children: [
                    const Text(
                      'Visit history',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.7,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${controller.visits.length} today',
                      style: const TextStyle(
                        color: muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (controller.visits.isEmpty)
                  const EmptyVisits()
                else
                  for (final visit in controller.visits)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: VisitCard(visit: visit),
                    ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: ActionBar(
          label: 'Log a visit',
          icon: Icons.add_rounded,
          onPressed: () => addVisit(context),
        ),
      ),
    );
  }
}

class DayPanel extends StatelessWidget {
  const DayPanel({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final date = MaterialLocalizations.of(context)
        .formatFullDate(DateTime.now());
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: CustomPaint(
        painter: _ContourPainter(),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(23),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'DAILY OVERVIEW',
                style: TextStyle(
                  color: mint,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.8,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Today’s visits',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                date,
                style: const TextStyle(color: Color(0xffd4e7df), fontSize: 14),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: mint,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  '$count ${count == 1 ? 'visit' : 'visits'} logged',
                  style: const TextStyle(
                    color: ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContourPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = forest);
    final paint = Paint()
      ..color = const Color(0xff478074).withValues(alpha: .65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final origin = Offset(size.width + 15, size.height * .38);
    for (var i = 0; i < 11; i++) {
      final radius = 25.0 + i * 13;
      final path = Path();
      for (var step = 0; step <= 80; step++) {
        final t = step / 80 * 6.283185307;
        final wobble = 1 + .10 * _wave(t * 3 + i * .16);
        final x = origin.dx + radius * wobble * _wave(t + 1.570796327);
        final y = origin.dy + radius * 1.15 * wobble * _wave(t);
        if (step == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, paint);
    }
  }

  double _wave(double t) => math.sin(t);

  @override
  bool shouldRepaint(covariant _ContourPainter oldDelegate) => false;
}

class SyncStrip extends StatelessWidget {
  const SyncStrip({super.key, required this.controller});
  final VisitController controller;

  @override
  Widget build(BuildContext context) {
    final pending = controller.pendingCount;
    final busy = controller.syncing;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            pending == 0
                ? Icons.cloud_done_outlined
                : Icons.cloud_upload_outlined,
            color: forest,
            size: 25,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pending == 0
                      ? 'All changes synced'
                      : busy
                      ? 'Syncing visits'
                      : '$pending awaiting sync',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                Text(
                  pending == 0
                      ? 'Saved on this device'
                      : controller.syncFailed
                      ? 'Send failed · will retry automatically'
                      : 'Saved locally · will retry automatically',
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ],
            ),
          ),
          if (pending > 0 && !busy)
            TextButton(onPressed: controller.sync, child: const Text('Retry')),
          if (busy)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
        ],
      ),
    );
  }
}

class EmptyVisits extends StatelessWidget {
  const EmptyVisits({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(20),
    ),
    child: const Column(
      children: [
        Icon(Icons.assignment_outlined, size: 38, color: forest),
        SizedBox(height: 14),
        Text(
          'No visits yet',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
        ),
        SizedBox(height: 6),
        Text(
          'Log your first shop visit to start today’s record.',
          textAlign: TextAlign.center,
          style: TextStyle(color: muted, height: 1.4),
        ),
      ],
    ),
  );
}

class VisitCard extends StatelessWidget {
  const VisitCard({super.key, required this.visit});
  final Visit visit;

  @override
  Widget build(BuildContext context) {
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(visit.createdAt));
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  visit.shop,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.5,
                  ),
                ),
              ),
              Text(time, style: const TextStyle(color: muted, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 7),
          Text(visit.note, style: const TextStyle(color: muted, height: 1.4)),
          const SizedBox(height: 13),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              StatusPill(
                label: visit.outcome.label,
                color: const Color(0xffe8eee8),
              ),
              StatusPill(
                label: visit.synced ? 'Synced' : 'Pending sync',
                color: visit.synced
                    ? const Color(0xffd4efdc)
                    : const Color(0xffffe8bb),
                icon: visit.synced
                    ? Icons.check_rounded
                    : Icons.schedule_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });
  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 15, color: ink),
          const SizedBox(width: 4),
        ],
        Text(
          label,
          style: const TextStyle(
            color: ink,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class ActionBar extends StatelessWidget {
  const ActionBar({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: paper,
      border: Border(top: BorderSide(color: line)),
    ),
    child: SafeArea(
      top: false,
      child: PageWidth(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
          child: SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: forest,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: onPressed,
              icon: Icon(icon),
              label: Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class LogVisitPage extends StatefulWidget {
  const LogVisitPage({super.key, required this.controller});
  final VisitController controller;

  @override
  State<LogVisitPage> createState() => _LogVisitPageState();
}

class _LogVisitPageState extends State<LogVisitPage> {
  final formKey = GlobalKey<FormState>();
  final shop = TextEditingController();
  final note = TextEditingController();
  VisitOutcome outcome = VisitOutcome.completed;
  bool saving = false;
  String? error;

  @override
  void dispose() {
    shop.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !formKey.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.controller.log(shop.text, outcome, note.text);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Could not save this visit. Your entries are still here. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      appBar: AppBar(
        backgroundColor: paper,
        leading: IconButton(
          tooltip: 'Back to visits',
          onPressed: saving ? null : () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text(
          'Fieldbook',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: PageWidth(
          child: Form(
            key: formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
              children: [
                const Text(
                  'NEW ENTRY',
                  style: TextStyle(
                    color: forest,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.7,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Log a visit',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.4,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Capture the details while they’re fresh.',
                  style: TextStyle(color: muted, fontSize: 15),
                ),
                const SizedBox(height: 28),
                const FieldLabel('Shop name'),
                TextFormField(
                  controller: shop,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Riverside Market',
                    prefixIcon: Icon(Icons.storefront_outlined),
                    counterText: '',
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a shop name'
                      : null,
                ),
                const SizedBox(height: 24),
                const FieldLabel('Outcome'),
                for (final item in VisitOutcome.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: saving
                          ? null
                          : () => setState(() => outcome = item),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        decoration: BoxDecoration(
                          color: outcome == item
                              ? const Color(0xffe0efe4)
                              : Colors.white,
                          border: Border.all(
                            color: outcome == item ? forest : line,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              outcome == item
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              color: outcome == item ? forest : muted,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              item.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                const FieldLabel('Note'),
                TextFormField(
                  controller: note,
                  maxLines: 4,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'What happened at the shop?',
                    alignLabelWithHint: true,
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Add a short note'
                      : null,
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      error!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 54,
                  child: FilledButton.icon(
                    onPressed: saving ? null : save,
                    style: FilledButton.styleFrom(
                      backgroundColor: forest,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.check_rounded),
                    label: Text(
                      saving ? 'Saving…' : 'Save visit',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.phone_android_rounded, size: 16, color: muted),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Saved on this phone first',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    ),
  );
}
