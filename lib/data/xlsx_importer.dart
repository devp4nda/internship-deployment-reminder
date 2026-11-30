import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:intl/intl.dart';
import 'package:xml/xml.dart';
import '../domain/models.dart';

/// Only these worksheet roles supply app data and cross-sheet validation.
const requiredDeploymentSheets = [
  'Student Rotation',
  'Assumptions and Rules',
  'Capacity Audit',
  'Proposed Plotting',
];

String? deploymentSheetRole(String name) {
  final normalized = normalize(name);
  if (normalized == 'assumptions') return 'Assumptions and Rules';
  for (final role in requiredDeploymentSheets) {
    if (normalized == normalize(role)) return role;
  }
  return null;
}

class SheetCell {
  const SheetCell(this.value, {this.formula = false});
  final String value;
  final bool formula;
}

class WorkbookData {
  WorkbookData(this.sheets, this.date1904);
  final Map<String, List<Map<int, SheetCell>>> sheets;
  final bool date1904;
  String text(Map<int, SheetCell> row, int column) =>
      row[column]?.value.trim() ?? '';
  DateTime? date(Map<int, SheetCell> row, int column) {
    final textValue = text(row, column);
    final number = double.tryParse(textValue);
    if (number != null && number > 0 && number < 100000) {
      if (!date1904 && number.floor() == 60) {
        return null; // Excel's fictitious leap day.
      }
      final origin = date1904
          ? DateTime.utc(1904)
          : DateTime.utc(1899, 12, number < 60 ? 31 : 30);
      return origin.add(Duration(days: number.floor()));
    }
    final iso = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})(?:T.*| .*)?$',
    ).firstMatch(textValue);
    if (iso != null) {
      final value = DateTime.utc(
        int.parse(iso[1]!),
        int.parse(iso[2]!),
        int.parse(iso[3]!),
      );
      return day(value) == textValue.substring(0, 10) ? value : null;
    }
    for (final pattern in ['MMM d, yyyy', 'MMMM d, yyyy', 'M/d/yyyy']) {
      try {
        return dateOnly(
          DateFormat(pattern, 'en_US').parseStrict(textValue, true),
        );
      } catch (_) {
        /* Try the next explicit format. */
      }
    }
    return null;
  }
}

/// OOXML only. Reads cached formula results, never runs formulas/macros or edits dates.
WorkbookData readWorkbook(Uint8List bytes) {
  if (bytes.length > 15 * 1024 * 1024) {
    throw const FormatException('Choose a workbook smaller than 15 MB.');
  }
  final archive = ZipDecoder().decodeBytes(bytes);
  if (archive.length > 1500 ||
      archive.fold<int>(0, (sum, file) => sum + file.size) > 60 * 1024 * 1024) {
    throw const FormatException('Workbook contents exceed the supported size.');
  }
  final files = {for (final file in archive) file.name: file};
  XmlDocument document(String path) {
    final file = files[path];
    if (file == null) {
      throw const FormatException('Required Excel XML part is missing.');
    }
    final value = utf8.decode(file.content);
    if (RegExp(r'<!DOCTYPE|<!ENTITY', caseSensitive: false).hasMatch(value)) {
      throw const FormatException('Unsupported XML declarations in workbook.');
    }
    return XmlDocument.parse(value);
  }

  final workbook = document('xl/workbook.xml');
  final date1904 = workbook
      .findAllElements('workbookPr')
      .any((p) => ['1', 'true'].contains(p.getAttribute('date1904')));
  final relationships = {
    for (final node in document(
      'xl/_rels/workbook.xml.rels',
    ).findAllElements('Relationship'))
      node.getAttribute('Id')!: node.getAttribute('Target')!,
  };
  final strings = files.containsKey('xl/sharedStrings.xml')
      ? document('xl/sharedStrings.xml')
            .findAllElements('si')
            .map((n) => n.findAllElements('t').map((t) => t.innerText).join())
            .toList()
      : <String>[];
  final sheets = <String, List<Map<int, SheetCell>>>{};
  for (final node in workbook.findAllElements('sheet')) {
    final name = node.getAttribute('name')!;
    // Optional planning sheets are not inputs to the app. Do not interpret
    // their layout, cells, or worksheet relationships.
    if (deploymentSheetRole(name) == null) continue;
    final target =
        relationships[node.getAttribute(
          'id',
          namespace:
              'http://schemas.openxmlformats.org/officeDocument/2006/relationships',
        )];
    if (target == null || target.contains('..')) {
      throw const FormatException('Unsupported worksheet relationship.');
    }
    final path = target.startsWith('/') ? target.substring(1) : 'xl/$target';
    final rows = <Map<int, SheetCell>>[];
    for (final row in document(path).findAllElements('row')) {
      final rowNumber =
          int.tryParse(row.getAttribute('r') ?? '') ?? rows.length + 1;
      if (rowNumber > 20000) {
        throw const FormatException('A worksheet exceeds 20,000 rows.');
      }
      while (rows.length < rowNumber) {
        rows.add({});
      }
      for (final cell in row.findElements('c')) {
        final ref = cell.getAttribute('r') ?? '';
        var col = 0;
        for (final code
            in RegExp(r'^[A-Z]+').stringMatch(ref)?.codeUnits ?? <int>[]) {
          col = col * 26 + code - 64;
        }
        if (col < 1 || col > 512) {
          throw const FormatException('Unsupported worksheet column range.');
        }
        var value = cell.getElement('v')?.innerText ?? '';
        final type = cell.getAttribute('t');
        if (type == 's') {
          final index = int.tryParse(value);
          if (index == null || index < 0 || index >= strings.length) {
            throw const FormatException('Invalid shared string reference.');
          }
          value = strings[index];
        } else if (type == 'inlineStr') {
          value = cell.findAllElements('t').map((n) => n.innerText).join();
        } else if (type == 'e') {
          value = ''; // An error never becomes a healthy zero or date.
        }
        rows[rowNumber - 1][col - 1] = SheetCell(
          value,
          formula: cell.getElement('f') != null,
        );
      }
    }
    sheets[name] = rows;
  }
  return WorkbookData(sheets, date1904);
}

String? canonicalSetting(String value) {
  return switch (normalize(value).replaceAll('–', '-')) {
    'clinical' => 'Clinical',
    'counselling' || 'counseling' => 'Counseling',
    'educational' || 'educational setting' => 'Educational',
    'io' ||
    'industrial-organizational' ||
    'industrial organizational' ||
    'industrial-organizational (io)' ||
    'industrial–organizational (io)' => 'IO',
    _ => null,
  };
}

class XlsxImporter {
  ImportPreview parse(Uint8List bytes, String filename, {String? label}) =>
      fromWorkbook(readWorkbook(bytes), filename, label: label);

  ImportPreview fromWorkbook(
    WorkbookData wb,
    String filename, {
    String? label,
  }) {
    final findings = <Finding>[];
    void issue(String value, {bool blocking = true}) =>
        findings.add(Finding(value, blocking: blocking));
    final roles = <String, List<Map<int, SheetCell>>>{};
    for (final role in requiredDeploymentSheets) {
      final matches = wb.sheets.entries
          .where((entry) => deploymentSheetRole(entry.key) == role)
          .toList();
      if (matches.length != 1) {
        issue(
          matches.isEmpty
              ? 'Missing required sheet: $role.'
              : 'Multiple sheets match $role; keep one authoritative sheet.',
        );
      } else {
        roles[role] = matches.single.value;
      }
    }
    final rows = roles['Student Rotation'] ?? [];
    final header = rows.indexWhere(
      (row) => row.values.any(
        (cell) => ['student', 'student name'].contains(normalize(cell.value)),
      ),
    );
    final assignments = <Assignment>[];
    final rules = <String>[];
    final seenStudents = <String>{};
    final seenIds = <String>{};
    if (header < 0) {
      issue(
        'Student Rotation: could not locate the Student / Student name header.',
      );
    } else {
      final columns = {
        for (final entry in rows[header].entries)
          normalize(entry.value.value): entry.key,
      };
      final nameColumn = columns['student'] ?? columns['student name']!;
      final idColumn = columns['student id'];
      if (idColumn == null) {
        issue(
          'Student identity uses exact normalized names. Review names before activation; spelling changes will not carry confirmations forward.',
          blocking: false,
        );
      }
      final mapping = <List<int>>[];
      for (var rotation = 1; rotation <= 4; rotation++) {
        final ordinal = ['1st', '2nd', '3rd', '4th'][rotation - 1];
        final fields = <int>[];
        for (final field in ['setting', 'hte', 'start', 'end']) {
          final column =
              columns['$ordinal $field'] ??
              columns['rotation $rotation $field'];
          if (column == null) {
            issue('Student Rotation: missing $ordinal $field column.');
          }
          fields.add(column ?? -1);
        }
        mapping.add(fields);
      }
      if (mapping.every((m) => m.every((column) => column >= 0))) {
        for (var index = header + 1; index < rows.length; index++) {
          final row = rows[index];
          final student = wb.text(row, nameColumn);
          if (student.isEmpty &&
              mapping
                  .expand((m) => m)
                  .every((column) => wb.text(row, column).isEmpty)) {
            continue;
          }
          final identity = idColumn == null
              ? normalize(student)
              : normalize(wb.text(row, idColumn));
          final studentKey = '${idColumn == null ? 'name' : 'id'}:$identity';
          final rowLabel = 'Student Rotation row ${index + 1}';
          if (student.isEmpty || identity.isEmpty) {
            issue('$rowLabel: missing student name or identity.');
            continue;
          }
          if (!seenStudents.add(studentKey)) {
            issue(
              '$rowLabel: duplicate student identity; resolve it before importing.',
            );
          }
          final studentAssignments = <Assignment>[];
          for (var rotation = 0; rotation < 4; rotation++) {
            final cols = mapping[rotation];
            final setting = canonicalSetting(wb.text(row, cols[0]));
            final hte = wb.text(row, cols[1]);
            final start = wb.date(row, cols[2]);
            final end = wb.date(row, cols[3]);
            if (setting == null ||
                hte.isEmpty ||
                start == null ||
                end == null) {
              issue(
                '$rowLabel, rotation ${rotation + 1}: missing/unknown setting, HTE, or date. Dates must be Excel dates, ISO dates, month-name dates, or M/d/yyyy.',
              );
              continue;
            }
            if (end.isBefore(start)) {
              issue('$rowLabel, rotation ${rotation + 1}: end precedes start.');
              continue;
            }
            final assignment = Assignment(
              student: student,
              studentKey: studentKey,
              rotation: rotation + 1,
              setting: setting,
              hte: hte,
              start: start,
              end: end,
            );
            if (!seenIds.add(assignment.id)) {
              issue('$rowLabel: duplicate assignment.');
            }
            studentAssignments.add(assignment);
            assignments.add(assignment);
          }
          if (studentAssignments.map((a) => a.setting).toSet().length != 4) {
            issue(
              '$rowLabel: each of the four internship settings must appear once.',
            );
          }
          for (var first = 0; first < studentAssignments.length; first++) {
            for (
              var second = first + 1;
              second < studentAssignments.length;
              second++
            ) {
              final a = studentAssignments[first],
                  b = studentAssignments[second];
              if (!a.end.isBefore(b.start) && !b.end.isBefore(a.start)) {
                issue('$rowLabel: overlapping rotation dates.');
              }
            }
          }
        }
      }
    }
    final ruleRows = roles['Assumptions and Rules'] ?? [];
    final rulesHeader = ruleRows.indexWhere(
      (row) => row.values.any((c) => normalize(c.value) == 'rule'),
    );
    if (rulesHeader < 0) {
      issue(
        'Rules sheet: supported Rule / Applied basis table not found.',
        blocking: false,
      );
    } else {
      final columns = {
        for (final entry in ruleRows[rulesHeader].entries)
          normalize(entry.value.value): entry.key,
      };
      final rc = columns['rule']!,
          bc = columns['applied basis'] ?? columns['basis'];
      if (bc == null) {
        issue('Rules sheet: missing Applied basis column.', blocking: false);
      } else {
        for (final row in ruleRows.skip(rulesHeader + 1)) {
          final rule = wb.text(row, rc), basis = wb.text(row, bc);
          if (rule.isEmpty) break;
          if (normalize(rule) == 'hte') break;
          rules.add('$rule: $basis');
        }
      }
    }
    final plan = Plan(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      label: label?.trim().isNotEmpty == true ? label!.trim() : filename,
      filename: filename,
      importedAt: DateTime.now().toUtc(),
      assignments: assignments,
      rules: rules,
    );
    _audit(wb, roles['Capacity Audit'] ?? [], plan, findings);
    _plotting(wb, roles['Proposed Plotting'] ?? [], plan, findings);
    issue(
      'Validation preserves plotted dates. Excel formulas, required workday calculations, holidays, and narrative rules are not fully recalculated. Review the source rules and findings.',
      blocking: false,
    );
    if (assignments.isEmpty) issue('No usable student assignments were found.');
    return ImportPreview(plan, findings);
  }

  void _audit(
    WorkbookData wb,
    List<Map<int, SheetCell>> rows,
    Plan plan,
    List<Finding> findings,
  ) {
    final header = rows.indexWhere(
      (row) =>
          row.values.any((cell) => normalize(cell.value) == 'hte') &&
          row.values.any((cell) => normalize(cell.value) == 'assigned'),
    );
    if (header < 0) {
      findings.add(
        const Finding(
          'Capacity Audit: supported HTE / Assigned table not found.',
          blocking: true,
        ),
      );
      return;
    }
    final columns = {
      for (final entry in rows[header].entries)
        normalize(entry.value.value): entry.key,
    };
    final settingColumn = columns['setting'] ?? columns['category'];
    if (settingColumn == null ||
        ![
          'hte',
          'start',
          'end',
          'assigned',
          'capacity',
        ].every(columns.containsKey)) {
      findings.add(
        const Finding(
          'Capacity Audit: missing setting/category, HTE, start, end, assigned, or capacity headers.',
          blocking: true,
        ),
      );
      return;
    }
    final covered = <String>{};
    final totals = <String, int>{};
    final actualGroups = plan.groupsByKey;
    for (var index = header + 1; index < rows.length; index++) {
      final row = rows[index];
      final setting = canonicalSetting(wb.text(row, settingColumn));
      final hte = wb.text(row, columns['hte']!);
      if (setting == null || hte.isEmpty) continue;
      final start = wb.date(row, columns['start']!),
          end = wb.date(row, columns['end']!);
      final count = int.tryParse(wb.text(row, columns['assigned']!));
      final capacity = int.tryParse(wb.text(row, columns['capacity']!));
      if (start == null ||
          end == null ||
          count == null ||
          capacity == null ||
          count < 0 ||
          capacity < 1) {
        findings.add(
          Finding(
            'Capacity Audit row ${index + 1}: dates, counts or cached formula values are missing/invalid.',
            blocking: true,
          ),
        );
        continue;
      }
      final key = deploymentGroupKey(hte, setting, start, end);
      // An audit can split a group by rotation stage. Sum those rows before comparing.
      totals.update(key, (value) => value + count, ifAbsent: () => count);
      covered.add(key);
      if (!actualGroups.containsKey(key)) {
        findings.add(
          Finding(
            'Capacity Audit row ${index + 1}: placement period is absent from Student Rotation.',
            blocking: true,
          ),
        );
      }
      if (count > capacity) {
        findings.add(
          Finding(
            'Capacity Audit row ${index + 1}: assigned count exceeds batch capacity. Review the stated exception in source rules.',
            blocking: true,
          ),
        );
      }
    }
    for (final entry in actualGroups.entries) {
      if (!covered.contains(entry.key) ||
          totals[entry.key] != entry.value.assignments.length) {
        findings.add(
          Finding(
            'Capacity Audit does not reconcile with ${entry.value.placement.hte} · ${entry.value.placement.setting}, ${day(entry.value.placement.start)} to ${day(entry.value.placement.end)} (${entry.value.assignments.length} students).',
            blocking: true,
          ),
        );
      }
    }
  }

  void _plotting(
    WorkbookData wb,
    List<Map<int, SheetCell>> rows,
    Plan plan,
    List<Finding> findings,
  ) {
    final header = rows.indexWhere(
      (row) => row.values.any((cell) => normalize(cell.value) == 'date'),
    );
    if (header < 0) {
      findings.add(
        const Finding(
          'Proposed Plotting: supported Date matrix not found.',
          blocking: true,
        ),
      );
      return;
    }
    final covered = <String, Set<String>>{};
    final unmatchedSpans = <String>{};
    final groupIndex = plan.groupsByKey;
    final spanPattern = RegExp(
      r'^([A-Za-z]+ \d{1,2}, \d{4}) to ([A-Za-z]+ \d{1,2}, \d{4})$',
    );
    for (final column in rows[header].entries) {
      if (['date', 'day'].contains(normalize(column.value.value))) continue;
      final displayHeader = normalize(
        column.value.value.split('\n').first,
      ).replaceAll('counselling', 'counseling');
      final placements = plan.groups.where((group) {
        final a = group.placement;
        final hteLabel = normalize(
          a.hte,
        ).replaceAll('counselling', 'counseling');
        final combined = normalize(
          '${a.setting} ${a.hte}',
        ).replaceAll('counselling', 'counseling');
        final stripped = displayHeader.replaceFirst(
          RegExp(r'^(clinical|counseling|io|educational)\s*-?\s*'),
          '',
        );
        return displayHeader == hteLabel ||
            displayHeader == combined ||
            stripped == hteLabel;
      }).toList();
      for (var index = header + 1; index < rows.length; index++) {
        final text = wb.text(rows[index], column.key);
        if (text.isEmpty || num.tryParse(text) != null) continue;
        final lines = text.split('\n').map((line) => line.trim()).toList();
        for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
          final match = spanPattern.firstMatch(lines[lineIndex]);
          if (match == null) continue;
          DateTime start, end;
          try {
            start = DateFormat(
              'MMM d, yyyy',
              'en_US',
            ).parseStrict(match[1]!, true);
            end = DateFormat(
              'MMM d, yyyy',
              'en_US',
            ).parseStrict(match[2]!, true);
          } catch (_) {
            findings.add(
              Finding(
                'Proposed Plotting row ${index + 1}: unsupported date span.',
                blocking: true,
              ),
            );
            continue;
          }
          final groups = placements
              .where(
                (group) =>
                    group.placement.start == start &&
                    group.placement.end == end,
              )
              .toList();
          if (groups.length != 1) {
            if (unmatchedSpans.add('${column.key}:${day(start)}:${day(end)}')) {
              findings.add(
                Finding(
                  'Proposed Plotting row ${index + 1}, column ${column.key + 1}: roster span ${day(start)} to ${day(end)} has no unique Student Rotation match.',
                  blocking: true,
                ),
              );
            }
            continue;
          }
          final key = groups.single.key;
          final names = covered.putIfAbsent(key, () => {});
          final blockNames = <String>{};
          for (
            var nameIndex = lineIndex + 1;
            nameIndex < lines.length;
            nameIndex++
          ) {
            final name = lines[nameIndex];
            if (name.isEmpty ||
                RegExp(
                  r'^\d+(st|nd|rd|th) setting|^\d+ interns',
                  caseSensitive: false,
                ).hasMatch(name) ||
                spanPattern.hasMatch(name)) {
              break;
            }
            names.add(normalize(name));
            // The date matrix intentionally repeats a roster on multiple days.
            if (!blockNames.add(normalize(name))) {
              findings.add(
                Finding(
                  'Proposed Plotting row ${index + 1}: duplicate roster entry.',
                  blocking: true,
                ),
              );
            }
          }
        }
      }
    }
    for (final entry in groupIndex.entries) {
      final expected = entry.value.assignments
          .map((a) => normalize(a.student))
          .toSet();
      final actual = covered[entry.key];
      if (actual == null ||
          actual.length != expected.length ||
          !actual.containsAll(expected)) {
        findings.add(
          Finding(
            'Proposed Plotting roster differs from Student Rotation for ${entry.value.placement.hte} · ${entry.value.placement.setting}, ${day(entry.value.placement.start)} to ${day(entry.value.placement.end)}.',
            blocking: true,
          ),
        );
      }
    }
    findings.add(
      const Finding(
        'Proposed Plotting roster spans are cross-checked. Daily occupancy cells and turnover exceptions require manual review; the app does not infer or approve exceptions.',
      ),
    );
  }
}
