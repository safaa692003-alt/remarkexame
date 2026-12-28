import 'dart:convert';
import 'dart:typed_data';
import 'package:intl/intl.dart';
import '../models/exam.dart';
import '../models/student_submission.dart';
import 'export_platform.dart' as platform_export;
import 'storage_service.dart';

class ExportService {

  /// Builds a real Excel (.xlsx) workbook bytes where every piece of information
  /// is placed in its own separate cell with RTL Arabic sheet layout.
  static Uint8List buildExamResultsXlsxBytes({
    required Exam exam,
    required List<StudentSubmission> submissions,
  }) {
    final headers = <String>[
      'م',
      'اسم الامتحان',
      'المادة',
      'اسم الطالب',
      'الرقم الجامعي / الجلوس',
      'البريد الإلكتروني',
      'الدرجة',
      'الدرجة الكلية',
      'النسبة المئوية',
      'الحالة',
      'الإجابات الصحيحة',
      'الإجابات الخاطئة',
      'الإجابات الفارغة',
      'الإجابات المكررة',
      'تاريخ التصحيح',
      'وقت التصحيح',
    ];

    final dateFmt = DateFormat('yyyy-MM-dd');
    final timeFmt = DateFormat('HH:mm');

    final rows = <List<dynamic>>[headers];
    for (int i = 0; i < submissions.length; i++) {
      final s = submissions[i];
      rows.add([
        i + 1,
        exam.title,
        exam.subject.isNotEmpty ? exam.subject : '-',
        s.studentName,
        s.studentId.isNotEmpty ? s.studentId : '-',
        s.studentEmail.isNotEmpty ? s.studentEmail : '-',
        double.parse(s.score.toStringAsFixed(s.score % 1 == 0 ? 0 : 2)),
        double.parse(s.maxScore.toStringAsFixed(s.maxScore % 1 == 0 ? 0 : 2)),
        '${s.percentage.toStringAsFixed(1)}%',
        s.percentage >= 50 ? 'ناجح' : 'راسب',
        s.correctCount,
        s.wrongCount,
        s.blankCount,
        s.multipleCount,
        dateFmt.format(s.gradedAt),
        timeFmt.format(s.gradedAt),
      ]);
    }

    final colWidths = <double>[
      6, // م
      22, // اسم الامتحان
      16, // المادة
      22, // اسم الطالب
      20, // الرقم
      24, // البريد
      10, // الدرجة
      12, // الدرجة الكلية
      14, // النسبة
      10, // الحالة
      14, // الصحيحة
      14, // الخاطئة
      14, // الفارغة
      14, // المكررة
      14, // التاريخ
      12, // الوقت
    ];

    return _encodeSimpleXlsx(
      sheetName: 'النتائج',
      rows: rows,
      colWidths: colWidths,
    );
  }

  /// Exports all student submissions for [exam] to a real Excel (.xlsx) file
  /// where every piece of information is in a separate cell, and opens the share sheet.
  static Future<void> exportExamResultsCsv({
    required Exam exam,
    required List<StudentSubmission> submissions,
  }) async {
    final xlsxBytes = buildExamResultsXlsxBytes(
      exam: exam,
      submissions: submissions,
    );

    final safeName = exam.title.replaceAll(RegExp(r'[^\w\u0600-\u06FF]+'), '_');
    final suggestedFileName = 'نتائج_$safeName.xlsx';

    await platform_export.saveOrShareXlsx(
      bytes: xlsxBytes,
      fileName: suggestedFileName,
      subject: 'نتائج امتحان: ${exam.title}',
      text: 'ملف نتائج امتحان ${exam.title} (${submissions.length} طالب)',
    );
  }

  static String _xmlEscape(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String _colLetter(int index) {
    var n = index + 1;
    final sb = StringBuffer();
    while (n > 0) {
      final rem = (n - 1) % 26;
      sb.writeCharCode(65 + rem);
      n = (n - 1) ~/ 26;
    }
    return sb.toString().split('').reversed.join();
  }

  static Uint8List _encodeSimpleXlsx({
    required String sheetName,
    required List<List<dynamic>> rows,
    required List<double> colWidths,
  }) {
    final sheetXml = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">')
      ..write(
          '<sheetViews><sheetView tabSelected="1" rightToLeft="1" workbookViewId="0"/></sheetViews>')
      ..write('<cols>');
    for (int i = 0; i < colWidths.length; i++) {
      final col = i + 1;
      sheetXml.write(
          '<col min="$col" max="$col" width="${colWidths[i]}" customWidth="1"/>');
    }
    sheetXml.write('</cols><sheetData>');

    for (int r = 0; r < rows.length; r++) {
      final rowIndex = r + 1;
      final styleId = r == 0 ? 1 : 2;
      sheetXml.write('<row r="$rowIndex">');
      final row = rows[r];
      for (int c = 0; c < row.length; c++) {
        final cellRef = '${_colLetter(c)}$rowIndex';
        final val = row[c];
        if (val is num) {
          sheetXml.write('<c r="$cellRef" s="$styleId"><v>$val</v></c>');
        } else {
          final escaped = _xmlEscape(val?.toString() ?? '');
          sheetXml.write(
              '<c r="$cellRef" t="inlineStr" s="$styleId"><is><t>$escaped</t></is></c>');
        }
      }
      sheetXml.write('</row>');
    }
    sheetXml.write('</sheetData></worksheet>');

    const contentTypesXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '</Types>';

    const relsXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>';

    final workbookXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="${_xmlEscape(sheetName)}" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>';

    const workbookRelsXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>';

    const stylesXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fonts count="2">'
        '<font><sz val="11"/><name val="Arial"/></font>'
        '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Arial"/></font>'
        '</fonts>'
        '<fills count="3">'
        '<fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FF1D4ED8"/><bgColor indexed="64"/></patternFill></fill>'
        '</fills>'
        '<borders count="2">'
        '<border><left/><right/><top/><bottom/><diagonal/></border>'
        '<border>'
        '<left style="thin"><color rgb="FFD1D5DB"/></left>'
        '<right style="thin"><color rgb="FFD1D5DB"/></right>'
        '<top style="thin"><color rgb="FFD1D5DB"/></top>'
        '<bottom style="thin"><color rgb="FFD1D5DB"/></bottom>'
        '<diagonal/>'
        '</border>'
        '</borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="3">'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        '<xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1">'
        '<alignment horizontal="center" vertical="center"/>'
        '</xf>'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1">'
        '<alignment horizontal="center" vertical="center"/>'
        '</xf>'
        '</cellXfs>'
        '</styleSheet>';

    final entries = <String, Uint8List>{
      '[Content_Types].xml': Uint8List.fromList(utf8.encode(contentTypesXml)),
      '_rels/.rels': Uint8List.fromList(utf8.encode(relsXml)),
      'xl/workbook.xml': Uint8List.fromList(utf8.encode(workbookXml)),
      'xl/_rels/workbook.xml.rels':
          Uint8List.fromList(utf8.encode(workbookRelsXml)),
      'xl/styles.xml': Uint8List.fromList(utf8.encode(stylesXml)),
      'xl/worksheets/sheet1.xml':
          Uint8List.fromList(utf8.encode(sheetXml.toString())),
    };

    return _buildZip(entries);
  }

  static Uint8List _buildZip(Map<String, Uint8List> files) {
    final output = BytesBuilder(copy: false);
    final centralDir = BytesBuilder(copy: false);
    int offset = 0;

    for (final entry in files.entries) {
      final nameBytes = utf8.encode(entry.key);
      final data = entry.value;
      final crc = _crc32(data);

      // Local file header (30 bytes + filename)
      final localHeader = ByteData(30)
        ..setUint32(0, 0x04034b50, Endian.little)
        ..setUint16(4, 20, Endian.little) // version needed
        ..setUint16(6, 0x0800, Endian.little) // UTF-8 filename flag
        ..setUint16(8, 0, Endian.little) // compression: store (0)
        ..setUint16(10, 0, Endian.little) // mod time
        ..setUint16(12, 0, Endian.little) // mod date
        ..setUint32(14, crc, Endian.little)
        ..setUint32(18, data.length, Endian.little)
        ..setUint32(22, data.length, Endian.little)
        ..setUint16(26, nameBytes.length, Endian.little)
        ..setUint16(28, 0, Endian.little);

      output.add(localHeader.buffer.asUint8List());
      output.add(nameBytes);
      output.add(data);

      // Central directory header (46 bytes + filename)
      final cdHeader = ByteData(46)
        ..setUint32(0, 0x02014b50, Endian.little)
        ..setUint16(4, 20, Endian.little)
        ..setUint16(6, 20, Endian.little)
        ..setUint16(8, 0x0800, Endian.little)
        ..setUint16(10, 0, Endian.little)
        ..setUint16(12, 0, Endian.little)
        ..setUint16(14, 0, Endian.little)
        ..setUint32(16, crc, Endian.little)
        ..setUint32(20, data.length, Endian.little)
        ..setUint32(24, data.length, Endian.little)
        ..setUint16(28, nameBytes.length, Endian.little)
        ..setUint16(30, 0, Endian.little)
        ..setUint16(32, 0, Endian.little)
        ..setUint16(34, 0, Endian.little)
        ..setUint16(36, 0, Endian.little)
        ..setUint32(38, 0, Endian.little)
        ..setUint32(42, offset, Endian.little);

      centralDir.add(cdHeader.buffer.asUint8List());
      centralDir.add(nameBytes);

      offset += 30 + nameBytes.length + data.length;
    }

    final cdBytes = centralDir.toBytes();
    final eocd = ByteData(22)
      ..setUint32(0, 0x06054b50, Endian.little)
      ..setUint16(4, 0, Endian.little)
      ..setUint16(6, 0, Endian.little)
      ..setUint16(8, files.length, Endian.little)
      ..setUint16(10, files.length, Endian.little)
      ..setUint32(12, cdBytes.length, Endian.little)
      ..setUint32(16, offset, Endian.little)
      ..setUint16(20, 0, Endian.little);

    output.add(cdBytes);
    output.add(eocd.buffer.asUint8List());
    return output.toBytes();
  }

  static int _crc32(Uint8List bytes) {
    int crc = 0xFFFFFFFF;
    for (final b in bytes) {
      crc ^= b;
      for (int i = 0; i < 8; i++) {
        if ((crc & 1) != 0) {
          crc = (crc >>> 1) ^ 0xEDB88320;
        } else {
          crc = crc >>> 1;
        }
      }
    }
    return (~crc) & 0xFFFFFFFF;
  }

  /// Sends an individual student's graded result and annotated answer sheet image
  /// via the device's email app (pre-filling recipient, subject, Arabic summary, and attachment),
  /// falling back to the native share sheet if no email client is available.
  static Future<void> emailStudentSubmission({
    required Exam exam,
    required StudentSubmission submission,
    String? recipientEmail,
  }) async {
    final to = (recipientEmail ?? submission.studentEmail).trim();
    final scoreStr = submission.score
        .toStringAsFixed(submission.score % 1 == 0 ? 0 : 1);
    final maxScoreStr = submission.maxScore
        .toStringAsFixed(submission.maxScore % 1 == 0 ? 0 : 1);
    final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(submission.gradedAt);

    final subject =
        'نتيجة امتحان: ${exam.title} - ${submission.studentName}';

    final buffer = StringBuffer()
      ..writeln('السلام عليكم،')
      ..writeln('')
      ..writeln('نتيجة امتحان: ${exam.title}')
      ..writeln(exam.subject.isNotEmpty ? 'المادة: ${exam.subject}' : '')
      ..writeln('اسم الطالب: ${submission.studentName}');
    if (submission.studentId.isNotEmpty) {
      buffer.writeln('رقم الجلوس / الجامعي: ${submission.studentId}');
    }
    buffer
      ..writeln('الدرجة: $scoreStr / $maxScoreStr (${submission.percentage.toStringAsFixed(1)}%)')
      ..writeln('الإجابات الصحيحة: ${submission.correctCount}')
      ..writeln('الإجابات الخاطئة: ${submission.wrongCount}')
      ..writeln('الإجابات الفارغة: ${submission.blankCount}');
    if (submission.multipleCount > 0) {
      buffer.writeln('الإجابات المكررة: ${submission.multipleCount}');
    }
    buffer
      ..writeln('تاريخ التصحيح: $dateStr')
      ..writeln('')
      ..writeln('تفاصيل الإجابات:');

    for (final q in submission.questionResults) {
      final studentAns = exam.labelForChoice(q.selectedChoice);
      final correctAns = exam.labelForChoice(q.correctChoice);
      final mark = switch (q.status) {
        AnswerStatus.correct => '✔',
        AnswerStatus.wrong => '✘',
        AnswerStatus.blank => '○',
        AnswerStatus.multiple => '!',
      };
      buffer.writeln(
        'س${q.questionNumber}: إجابة الطالب ($studentAns) | الصحيح ($correctAns) [$mark]',
      );
    }

    buffer
      ..writeln('')
      ..writeln('مرفق صورة ورقة الإجابة المصححة.');

    final body = buffer.toString();

    final attachmentBytes = await StorageService.instance
        .loadAnnotatedImageBytes(submission.annotatedImagePath);
    String? attachmentFileName;
    if (attachmentBytes != null) {
      final safeStudent = submission.studentName
          .replaceAll(RegExp(r'[^\w\u0600-\u06FF]+'), '_');
      final safeExam =
          exam.title.replaceAll(RegExp(r'[^\w\u0600-\u06FF]+'), '_');
      attachmentFileName = 'ورقة_${safeStudent}_$safeExam.png';
    }

    await platform_export.shareOrEmailStudent(
      to: to,
      subject: subject,
      body: body,
      attachmentBytes: attachmentBytes,
      attachmentFileName: attachmentFileName,
    );
  }
}
