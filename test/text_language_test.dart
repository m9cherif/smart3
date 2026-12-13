import 'package:flutter_test/flutter_test.dart';

import 'package:smart_student_ai/ai_service.dart';
import 'package:smart_student_ai/app_controller.dart';

void main() {
  group('AIService.detectTextLanguage', () {
    test('detects Arabic documents', () {
      expect(
        AIService.detectTextLanguage(
          'بسم الله الرحمن الرحيم. هذا نص عربي طويل بما يكفي للكشف عن اللغة.',
        ),
        AppLanguage.arabic,
      );
    });

    test('detects French documents', () {
      expect(
        AIService.detectTextLanguage(
          'La photosynthèse est le processus par lequel les plantes vertes '
          'convertissent la lumière du soleil en énergie chimique. '
          "C'est une réaction essentielle à la vie sur Terre.",
        ),
        AppLanguage.french,
      );
    });

    test('falls back to English', () {
      expect(
        AIService.detectTextLanguage(
          'Photosynthesis is the process by which green plants convert '
          'sunlight into chemical energy.',
        ),
        AppLanguage.english,
      );
    });

    test('empty text falls back to English', () {
      expect(AIService.detectTextLanguage(''), AppLanguage.english);
    });
  });
}
