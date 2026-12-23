import 'package:flowconsent/flowconsent.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const screen = {
  'title': 'Your privacy',
  'description': 'Choose.',
  'acceptAll': 'Accept all',
  'rejectAll': 'Reject all',
  'customize': 'Customise',
  'save': 'Save',
  'privacyPolicy': 'Privacy policy',
  'necessary': 'Necessary',
  'categories': [
    {'id': 'analytics', 'label': 'Audience'},
    {'id': 'marketing', 'label': 'Advertising'},
  ],
  'privacyPolicyUrl': 'https://example.com/privacy',
};

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  var required = true;
  var online = true;

  Map<String, Object?> decision(bool valid, [Map? args]) => {
        'allowed': {
          'functional': true,
          'analytics': args?['analytics'] ?? false,
          'marketing': args?['marketing'] ?? false,
        },
        'services': args?['services'] ?? <String, bool>{},
        'reason': valid ? 'ok' : 'no_cookie',
        'hasValidConsent': valid,
        'decidedAtMs': valid ? 1000 : null,
      };

  setUp(() {
    calls.clear();
    required = true;
    online = true;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(FlowConsent.channel,
        (call) async {
      calls.add(call);
      switch (call.method) {
        case 'fetchRemoteConfig':
          if (!online) throw PlatformException(code: 'config_unavailable');
          return {'configHash': 'h1', 'screen': screen};
        case 'screenContent':
          return screen;
        case 'shouldShowConsentScreen':
          return required;
        case 'setConsent':
          return decision(true, call.arguments as Map);
        case 'configure':
          return null;
        default:
          return decision(false);
      }
    });
  });

  test('denied by default, by category and by service', () {
    const none = ConsentDecision();
    expect(none.can('analytics'), isFalse);
    expect(none.can('unknown-service'), isFalse);
    expect(none.can('functional'), isTrue);
  });

  test('a choice updates the listenable', () async {
    await FlowConsent.setConsent(
        analytics: true, marketing: false, services: {'hotjar': true});
    expect(FlowConsent.decision.value.can('analytics'), isTrue);
    expect(FlowConsent.decision.value.can('marketing'), isFalse);
    expect(FlowConsent.decision.value.can('hotjar'), isTrue);
  });

  Future<void> pumpGate(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: FlowConsentGate(child: Text('App')))));
    await tester.pumpAndSettle();
  }

  testWidgets('reject all denies everything and closes the screen',
      (tester) async {
    await pumpGate(tester);
    await tester.tap(find.text('Reject all'));
    await tester.pumpAndSettle();
    final args = calls.lastWhere((c) => c.method == 'setConsent').arguments;
    expect(args['analytics'], isFalse);
    expect(args['marketing'], isFalse);
    expect(find.text('Reject all'), findsNothing);
  });

  testWidgets('accept and reject have the same size, nothing is pre-ticked',
      (tester) async {
    await pumpGate(tester);
    expect(tester.getSize(find.widgetWithText(FilledButton, 'Accept all')),
        tester.getSize(find.widgetWithText(FilledButton, 'Reject all')));
    await tester.tap(find.text('Customise'));
    await tester.pumpAndSettle();
    final audience = tester.widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, 'Audience'));
    expect(audience.value, isFalse);
    await tester.tap(find.text('Audience'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final args = calls.lastWhere((c) => c.method == 'setConsent').arguments;
    expect(args['analytics'], isTrue);
    expect(args['marketing'], isFalse);
  });

  testWidgets('stays hidden where no banner is required', (tester) async {
    required = false;
    await pumpGate(tester);
    expect(find.text('Accept all'), findsNothing);
  });

  testWidgets('asks anyway when the server cannot be reached', (tester) async {
    online = false;
    await pumpGate(tester);
    expect(find.text('Accept all'), findsOneWidget);
  });
}
