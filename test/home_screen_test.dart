import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dailybrief/controllers/voice_command_controller.dart';
import 'package:dailybrief/screens/home_screen.dart';
import 'package:dailybrief/services/command_service.dart';

void main() {
  testWidgets('kartu Gemini memakai teks TTS, berlabel kecil, dan bisa di-scroll',
      (tester) async {
    const jawaban =
        'Hujan terjadi karena uap air di udara mendingin dan mengembun menjadi '
        'tetesan awan, lalu jatuh ke bumi karena gravitasi. Proses ini berulang '
        'terus-menerus sehingga disebut siklus air. Di Indonesia, musim hujan '
        'dipengaruhi angin monsun dari Samudra Hindia dan Laut China Selatan.';
    final controller = VoiceCommandController()
      ..state = VoiceState.speaking
      ..speakingDone = true
      ..result = CommandResult(
        type: CommandType.askAI,
        title: 'Jawaban AI',
        spokenText: jawaban,
        // Sengaja dibedakan: yang tampil harus [spokenText], bukan [displayValue].
        displayValue: 'Jawaban singkat',
        icon: Icons.smart_toy,
      );

    await tester.pumpWidget(MaterialApp(home: HomeScreen(controller: controller)));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Dijawab oleh Gemini'), findsOneWidget);
    expect(find.text(jawaban), findsOneWidget);
    expect(find.text('Jawaban singkat'), findsNothing);

    final scroll = find.byType(SingleChildScrollView);
    expect(scroll, findsOneWidget);
    final constrained = find.ancestor(
      of: scroll,
      matching: find.byType(ConstrainedBox),
    );
    final maxHeights = constrained.evaluate().map(
          (element) => (element.widget as ConstrainedBox).constraints.maxHeight,
        );
    expect(maxHeights, contains(predicate<double>((max) => max < double.infinity)));
  });
}
