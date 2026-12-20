import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'log_visit_page.dart';
import 'theme.dart';
import 'visits.dart';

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
    return Scaffold(
      body: SafeArea(
        child: PageWidth(
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final visits = controller.visits;
              final currentDate = controller.now();
              return CustomScrollView(
                slivers: [
                  const SliverPadding(
                    padding: EdgeInsets.fromLTRB(22, 18, 22, 0),
                    sliver: SliverToBoxAdapter(child: Brand()),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(22, 24, 22, 0),
                    sliver: SliverToBoxAdapter(
                      child: DayPanel(count: visits.length, date: currentDate),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
                    sliver: SliverToBoxAdapter(
                      child: SyncStrip(controller: controller),
                    ),
                  ),
                  if (controller.error != null)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              controller.error!,
                              style: const TextStyle(color: Colors.red),
                            ),
                            TextButton(
                              onPressed: controller.refresh,
                              child: const Text('Reload'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(22, 28, 22, 14),
                    sliver: SliverToBoxAdapter(
                      child: Row(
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
                            '${visits.length} today',
                            style: const TextStyle(
                              color: muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (visits.isEmpty)
                    const SliverPadding(
                      padding: EdgeInsets.fromLTRB(22, 0, 22, 28),
                      sliver: SliverToBoxAdapter(child: EmptyVisits()),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
                      sliver: SliverList.builder(
                        itemCount: visits.length,
                        itemBuilder: (context, index) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: VisitCard(visit: visits[index]),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
      bottomNavigationBar: ActionBar(
        label: 'Log a visit',
        icon: Icons.add_rounded,
        onPressed: () => addVisit(context),
      ),
    );
  }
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

class DayPanel extends StatelessWidget {
  const DayPanel({super.key, required this.count, required this.date});
  final int count;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final formattedDate = MaterialLocalizations.of(context)
        .formatFullDate(date);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: RepaintBoundary(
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
                  formattedDate,
                  style: const TextStyle(
                    color: Color(0xffd4e7df),
                    fontSize: 14,
                  ),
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
