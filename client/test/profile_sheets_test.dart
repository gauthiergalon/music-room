import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/widgets/edit_sheet.dart';
import 'package:mobile/widgets/option_sheet.dart';
import 'package:mobile/widgets/profile/profile_dialogs.dart';

/// Pumps a button that runs [open] in a context under MaterialApp.
Future<void> pumpOpener(
  WidgetTester tester,
  Future<void> Function(BuildContext context) open,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => open(context),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the privacy sheet returns the chosen level', (tester) async {
    String? chosen;
    await pumpOpener(tester, (context) async {
      chosen = await showPrivacySheet(context, 'Public');
    });

    expect(find.text('Profile privacy'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    await tester.tap(find.text('Friends'));
    await tester.pumpAndSettle();

    expect(chosen, 'Friends');
    expect(find.text('Profile privacy'), findsNothing);
  });

  testWidgets('music tastes are picked as chips, custom ones included', (
    tester,
  ) async {
    List<String>? saved;
    await pumpOpener(
      tester,
      (context) => showFavoriteGenresSheet(
        context,
        current: const ['jazz', 'Synthwave'],
        onSave: (genres) async {
          saved = genres;
          return true;
        },
      ),
    );

    // Current genres are selected, matched to the suggestions whatever their case.
    expect(
      tester
          .widget<FilterChip>(find.widgetWithText(FilterChip, 'Jazz'))
          .selected,
      isTrue,
    );
    expect(find.widgetWithText(FilterChip, 'Synthwave'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilterChip, 'Rock'));
    await tester.tap(find.widgetWithText(FilterChip, 'Jazz'));
    await tester.enterText(find.byType(TextField), 'City pop');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(saved, ['Synthwave', 'Rock', 'City pop']);
    expect(find.text('Music tastes'), findsNothing);
  });

  testWidgets('the password sheet checks the fields before saving', (
    tester,
  ) async {
    ({String current, String next})? saved;
    await pumpOpener(
      tester,
      (context) => showPasswordSheet(
        context,
        onSave: (passwords) async {
          saved = passwords;
          return true;
        },
      ),
    );

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'old-password');
    await tester.enterText(fields.at(1), 'short');
    await tester.enterText(fields.at(2), 'other');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('At least 8 characters'), findsOneWidget);
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(saved, isNull);

    await tester.enterText(fields.at(1), 'new-password');
    await tester.enterText(fields.at(2), 'new-password');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved, (current: 'old-password', next: 'new-password'));
    expect(find.text('Change password'), findsNothing);
  });

  testWidgets('an edit sheet stays open when saving fails', (tester) async {
    var attempts = 0;
    await pumpOpener(
      tester,
      (context) => showTextEditSheet(
        context,
        title: 'Change username',
        label: 'Username',
        icon: Icons.alternate_email,
        initialValue: 'old',
        onSave: (value) async => ++attempts > 1,
      ),
    );

    await tester.enterText(find.byType(TextFormField), 'new_name');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Change username'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Change username'), findsNothing);
  });

  testWidgets('the side sheet slides in and closes with its button', (
    tester,
  ) async {
    await pumpOpener(
      tester,
      (context) => showSideSheet(
        context,
        title: 'My room',
        builder: (_) => const Text('people'),
      ),
    );
    expect(find.text('My room'), findsOneWidget);
    expect(find.text('people'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('people'), findsNothing);
  });
}
