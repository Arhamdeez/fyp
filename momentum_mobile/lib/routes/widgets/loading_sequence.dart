/// Route search wait, using the same mark-and-wordmark screen as the rest of the app.
library;

import 'package:flutter/material.dart';

import '../../ui/momentum_mark.dart';
import '../models/route_model.dart';

class LoadingSequence extends StatelessWidget {
  const LoadingSequence({super.key, required this.phase});

  final LoadingPhase phase;

  @override
  Widget build(BuildContext context) {
    final message = phase.message;
    return MomentumLoading(
      caption: message.isEmpty ? null : message,
    );
  }
}
