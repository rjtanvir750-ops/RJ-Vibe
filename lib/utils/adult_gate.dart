import 'package:flutter/material.dart';

import '../state/app_state.dart';

/// Shows the 18+ disclaimer and enables the hidden adult folder when the
/// user confirms. Returns true only when access was granted.
Future<bool> confirmAdultAccess(BuildContext context, AppState state) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF1F1F24),
      title: Text(state.tr('18+ content', '১৮+ কনটেন্ট')),
      content: Text(
        state.tr(
          'This folder contains adult websites and is only for users aged 18 or older. Continue?',
          'এই ফোল্ডারে প্রাপ্তবয়স্কদের ওয়েবসাইট আছে। এটি শুধু ১৮ বছর বা তার বেশি বয়সীদের জন্য। চালিয়ে যাবেন?',
        ),
        style: const TextStyle(fontSize: 13),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(state.tr('Cancel', 'বাতিল')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(
            state.tr('I am 18+', 'আমি ১৮+'),
            style: const TextStyle(
              color: Color(0xFFEF4444),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
  if (ok == true) {
    state.setShowAdultSites(true);
    return true;
  }
  return false;
}
