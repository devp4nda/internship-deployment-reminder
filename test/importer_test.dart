import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/data/xlsx_importer.dart';

Map<int, SheetCell> row(List<String> values) => {
  for (var i = 0; i < values.length; i++) i: SheetCell(values[i]),
};
WorkbookData fixture({bool optional = false, bool rulesAlias = true}) {
  final studentHeaders = [
    'Student',
    for (final ordinal in ['1st', '2nd', '3rd', '4th'])
      for (final field in ['Setting', 'HTE', 'Start', 'End']) '$ordinal $field',
  ];
  const settings = ['Clinical', 'Counselling', 'Educational', 'IO'];
  final sheets = <String, List<Map<int, SheetCell>>>{
    'Student Rotation': [
      row(['Fictional title']),
      {},
      row(studentHeaders),
      row([
        'Sample Intern',
        for (var i = 0; i < 4; i++) ...[
          settings[i],
          'Example $i',
          '2027-0${i + 1}-01',
          '2027-0${i + 1}-10',
        ],
      ]),
    ],
    rulesAlias ? 'Assumptions' : 'Assumptions and Rules': [
      row(['Rule', 'Applied basis']),
      row(['Example rule', 'Fictional sample only']),
    ],
    'Capacity Audit': [
      row(['Category', 'HTE', 'Start', 'End', 'Assigned', 'Capacity']),
      for (var i = 0; i < 4; i++)
        row([
          settings[i],
          'Example $i',
          '2027-0${i + 1}-01',
          '2027-0${i + 1}-10',
          '1',
          '2',
        ]),
    ],
    'Proposed Plotting': [
      row([
        'Date',
        'Clinical Example 0',
        'Counselling Example 1',
        'Educational Example 2',
        'IO Example 3',
      ]),
      row([
        '2027-01-01',
        for (final month in ['Jan', 'Feb', 'Mar', 'Apr'])
          '1 interns in this date span\n1st setting | 1 interns\n$month 1, 2027 to $month 10, 2027\nSample Intern',
      ]),
    ],
  };
  if (optional) sheets['January Target'] = [];
  return WorkbookData(sheets, false);
}

void main() {
  test('Imports an XLSX with exactly four sheets; ignores optional layouts', () {
    Uint8List workbook({required bool withOptionalSheets}) {
      final zip = Archive();
      void part(String name, String xml) {
        final bytes = utf8.encode(xml);
        zip.addFile(ArchiveFile(name, bytes.length, bytes));
      }

      final sheets = fixture(rulesAlias: false).sheets.entries.toList();
      part(
        'xl/workbook.xml',
        '<workbook xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
            '${[for (var i = 0; i < sheets.length; i++) '<sheet name="${sheets[i].key}" r:id="r$i"/>'].join()}'
            '${withOptionalSheets ? '<sheet name="January Target" r:id="optional"/><sheet name="Other Planning" r:id="unused"/>' : ''}'
            '</sheets></workbook>',
      );
      part(
        'xl/_rels/workbook.xml.rels',
        '<Relationships>'
            '${[for (var i = 0; i < sheets.length; i++) '<Relationship Id="r$i" Target="worksheets/sheet$i.xml"/>'].join()}'
            '<Relationship Id="optional" Target="worksheets/optional.xml"/>'
            '</Relationships>',
      );
      for (var i = 0; i < sheets.length; i++) {
        part(
          'xl/worksheets/sheet$i.xml',
          '<worksheet><sheetData>'
              '${[for (var r = 0; r < sheets[i].value.length; r++) '<row r="${r + 1}">${sheets[i].value[r].entries.map((c) => '<c r="${String.fromCharCode(65 + c.key)}${r + 1}" t="inlineStr"><is><t>${htmlEscape.convert(c.value.value)}</t></is></c>').join()}</row>'].join()}'
              '</sheetData></worksheet>',
        );
      }
      // This optional sheet exceeds the app's supported row/column layout.
      // The other optional sheet intentionally has no worksheet relationship.
      if (withOptionalSheets) {
        part(
          'xl/worksheets/optional.xml',
          '<worksheet><sheetData><row r="20001"><c r="ZZZ20001"><v>1</v></c></row></sheetData></worksheet>',
        );
      }
      return Uint8List.fromList(ZipEncoder().encode(zip));
    }

    for (final optional in [false, true]) {
      final bytes = workbook(withOptionalSheets: optional);
      expect(readWorkbook(bytes).sheets.keys, requiredDeploymentSheets);
      final preview = XlsxImporter().parse(bytes, 'fictional.xlsx');
      expect(
        preview.canActivate,
        isTrue,
        reason: preview.findings.map((f) => f.message).join('\n'),
      );
      expect(preview.plan.assignments.length, 4);
      expect(preview.plan.rules, ['Example rule: Fictional sample only']);
    }
  });
  test('Duplicate required roles block activation instead of guessing', () {
    final data = fixture();
    data.sheets['Assumptions and Rules'] = data.sheets['Assumptions']!;
    final preview = XlsxImporter().fromWorkbook(data, 'fictional.xlsx');
    expect(preview.canActivate, isFalse);
    expect(
      preview.findings.any(
        (f) => f.blocking && f.message.contains('Multiple sheets match'),
      ),
      isTrue,
    );
  });
  test(
    'Finds non-first-row headers; optional January sheet and rules alias accepted',
    () {
      for (final optional in [true, false]) {
        for (final alias in [true, false]) {
          final preview = XlsxImporter().fromWorkbook(
            fixture(optional: optional, rulesAlias: alias),
            'fictional.xlsx',
          );
          expect(
            preview.canActivate,
            isTrue,
            reason: preview.findings
                .where((f) => f.blocking)
                .map((f) => f.message)
                .join('\n'),
          );
          expect(preview.plan.studentCount, 1);
          expect(preview.plan.assignments.length, 4);
        }
      }
    },
  );
  test('Missing required role blocks activation', () {
    for (final role in [
      'Student Rotation',
      'Assumptions',
      'Capacity Audit',
      'Proposed Plotting',
    ]) {
      final data = fixture()..sheets.remove(role);
      expect(
        XlsxImporter().fromWorkbook(data, 'fictional.xlsx').canActivate,
        isFalse,
      );
    }
  });
  test('Duplicate identity and overlapping dates block activation', () {
    final data = fixture();
    data.sheets['Student Rotation']!.add(data.sheets['Student Rotation']!.last);
    expect(
      XlsxImporter()
          .fromWorkbook(data, 'fictional.xlsx')
          .findings
          .any((f) => f.blocking && f.message.contains('duplicate student')),
      isTrue,
    );
    final overlaps = fixture();
    overlaps.sheets['Student Rotation']!.last[7] = const SheetCell(
      '2027-01-05',
    );
    expect(
      XlsxImporter()
          .fromWorkbook(overlaps, 'fictional.xlsx')
          .findings
          .any((f) => f.message.contains('overlapping')),
      isTrue,
    );
  });
  test('Audit mismatch and roster conflict block without trusting PASS', () {
    final data = fixture();
    data.sheets['Capacity Audit']![1][4] = const SheetCell('2');
    expect(
      XlsxImporter().fromWorkbook(data, 'fictional.xlsx').canActivate,
      isFalse,
    );
    final roster = fixture();
    roster.sheets['Proposed Plotting']![1][1] = const SheetCell(
      '1st setting | 1 interns\nJan 1, 2027 to Jan 10, 2027\nDifferent Fictional Intern',
    );
    expect(
      XlsxImporter()
          .fromWorkbook(roster, 'fictional.xlsx')
          .findings
          .any((f) => f.blocking && f.message.contains('roster differs')),
      isTrue,
    );
  });
  test(
    'Repeated date-matrix rosters and Counseling spelling remain compatible',
    () {
      final data = fixture();
      data.sheets['Student Rotation']!.last[6] = const SheetCell(
        'Counselling Example 1',
      );
      data.sheets['Capacity Audit']![2][1] = const SheetCell(
        'Counselling Example 1',
      );
      data.sheets['Proposed Plotting']!.add(
        Map.from(data.sheets['Proposed Plotting']!.last),
      );
      final preview = XlsxImporter().fromWorkbook(data, 'fictional.xlsx');
      expect(
        preview.canActivate,
        isTrue,
        reason: preview.findings
            .where((f) => f.blocking)
            .map((f) => f.message)
            .join('\n'),
      );
    },
  );
  test(
    'Dates support 1900 and 1904 systems and reject invalid calendar dates',
    () {
      final wb = WorkbookData({}, false);
      expect(wb.date(row(['1']), 0), DateTime.utc(1900, 1, 1));
      expect(wb.date(row(['61']), 0), DateTime.utc(1900, 3, 1));
      expect(wb.date(row(['60']), 0), isNull);
      expect(
        WorkbookData({}, true).date(row(['1']), 0),
        DateTime.utc(1904, 1, 2),
      );
      expect(wb.date(row(['2027-02-30']), 0), isNull);
      expect(wb.date(row(['03/04/2027']), 0), DateTime.utc(2027, 3, 4));
      expect(wb.date(row(['']), 0), isNull);
    },
  );
  test('Reads OOXML inline strings, shared strings and cached formulas', () {
    final zip = Archive();
    void part(String name, String xml) {
      final bytes = utf8.encode(xml);
      zip.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    part(
      'xl/workbook.xml',
      '<workbook xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Student Rotation" r:id="r1"/></sheets></workbook>',
    );
    part(
      'xl/_rels/workbook.xml.rels',
      '<Relationships><Relationship Id="r1" Target="worksheets/sheet1.xml"/></Relationships>',
    );
    part('xl/sharedStrings.xml', '<sst><si><t>Shared sample</t></si></sst>');
    part(
      'xl/worksheets/sheet1.xml',
      '<worksheet><sheetData><row r="3"><c r="A3" t="s"><v>0</v></c><c r="B3" t="inlineStr"><is><t>Inline sample</t></is></c><c r="C3"><f>1+1</f><v>2</v></c></row></sheetData></worksheet>',
    );
    final wb = readWorkbook(Uint8List.fromList(ZipEncoder().encode(zip)));
    expect(wb.sheets['Student Rotation']!.length, 3);
    expect(wb.text(wb.sheets['Student Rotation']!.last, 0), 'Shared sample');
    expect(wb.text(wb.sheets['Student Rotation']!.last, 1), 'Inline sample');
    expect(wb.sheets['Student Rotation']!.last[2]!.formula, isTrue);
    expect(wb.text(wb.sheets['Student Rotation']!.last, 2), '2');
  });
}
