import 'package:flutter/material.dart';

import '../telemetry/known_car_issues.dart';
import '../telemetry/ride_record.dart';
import '../theme/momentum_theme.dart';
import '../ui/app_chrome.dart';

/// Everything that was left off the short Drive heading.
class DriveReadingsScreen extends StatelessWidget {
  const DriveReadingsScreen({
    super.key,
    required this.headline,
    required this.detail,
    required this.meta,
    required this.notes,
    required this.rows,
    required this.report,
  });

  final String headline;
  final String detail;
  final String meta;
  final List<DriveNote> notes;
  final List<(String, String)> rows;
  final CarCautionReport report;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(headline, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: AppRefresh(
        onRefresh: () async {},
        child: ListView(
        physics: AppRefresh.scrollPhysics,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Row(
            children: [
              Expanded(child: Text(meta, style: Theme.of(context).textTheme.bodySmall)),
              InfoButton(title: headline, message: detail),
            ],
          ),
          const SizedBox(height: 22),
          const SectionLabel('What happened'),
          const SizedBox(height: 10),
          AppPanel(
            child: Column(
              children: [
                for (final note in notes) _note(context, note),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(child: SectionLabel('If you keep this up · ${report.vehicleLabel}')),
              const InfoButton(
                title: 'Problems',
                message: 'Common problems for this model. Not a live lookup.',
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (report.clear)
            AppPanel(
              accent: MomentumColors.good,
              child: Row(
                children: [
                  const Expanded(child: Text('None')),
                  InfoButton(title: report.vehicleLabel, message: report.clearLine),
                ],
              ),
            )
          else
            for (final item in report.items) ...[
              AppPanel(
                accent: MomentumColors.warn,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(item.title, style: Theme.of(context).textTheme.titleMedium),
                    ),
                    InfoButton(title: item.title, message: item.plain),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
          const SizedBox(height: 12),
          const SectionLabel('From the scanner'),
          const SizedBox(height: 10),
          AppPanel(
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 120,
                        child: Text(rows[i].$1, style: Theme.of(context).textTheme.bodySmall),
                      ),
                      Expanded(child: Text(rows[i].$2)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _note(BuildContext context, DriveNote note) {
    final color = switch (note.tone) {
      RideVerdict.good => MomentumColors.good,
      RideVerdict.moderate => MomentumColors.warn,
      RideVerdict.harsh => MomentumColors.bad,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SizedBox(
              width: 8,
              height: 8,
              child: DecoratedBox(decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(note.title, style: Theme.of(context).textTheme.bodySmall),
                Text(note.line),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
