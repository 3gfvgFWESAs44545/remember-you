import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/app/face_picker.dart';

void main() {
  test('initials come from the first and last name', () {
    expect(initialsOf('Emma Reed'), 'ER');
    expect(initialsOf('Emma'), 'EM');
    expect(initialsOf('@sam'), 'SA');
    expect(initialsOf(' '), '?');
  });

  testWidgets('tapping a face picks that person', (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => FacePicker(
              options: [
                for (final name in ['Emma Reed', 'James Reed'])
                  FaceOption(
                    label: name,
                    selected: picked == name,
                    onTap: () => setState(() => picked = name),
                  ),
                FaceOption(
                  label: 'Just a task',
                  icon: Icons.checklist_rounded,
                  selected: picked == null,
                  onTap: () => setState(() => picked = null),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('Emma'), findsOneWidget);
    expect(find.text('Just a task'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('James Reed'));
    await tester.pump();
    expect(picked, 'James Reed');
    expect(
      tester.getSemantics(find.bySemanticsLabel('James Reed')),
      matchesSemantics(
        label: 'James Reed',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        hasTapAction: true,
      ),
    );
  });
}
