import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:xml/xml.dart';

import '../../domain/models/extracted_artifact.dart';

/// Local-first PDF & Document Preprocessor supporting `.pdf`, `.docx`, `.txt`, and `.md`.
/// Extracts document properties, SHA-256 hash, opening distinctive sentences,
/// and regex-verified DOIs, ISBNs, and arXiv IDs.
class DocumentPreprocessor {
  static final RegExp doiRegex = RegExp(
    r'\b(10\.\d{4,9}/[-._;()/:A-Za-z0-9]+)\b',
  );

  static final RegExp arxivExplicitRegex = RegExp(
    r'arXiv:\s*(\d{4}\.\d{4,5}(?:v\d+)?)',
    caseSensitive: false,
  );

  static final RegExp isbnRegex = RegExp(
    r'\b(?:ISBN(?:-1[03])?:?\s*)?((?:97[89][-\s]?)?\d{1,5}[-\s]?\d{1,7}[-\s]?\d{1,7}[-\s]?[\dXx])\b',
    caseSensitive: false,
  );

  Future<ExtractedArtifact> processDocument({
    required Uint8List bytes,
    required String fileName,
    String? filePath,
  }) async {
    final sha256Hex = sha256.convert(bytes).toString();
    final sha1Hex = sha1.convert(bytes).toString();
    final lowerName = fileName.toLowerCase();

    DocumentMetadata metadata;
    String mimeType;

    if (lowerName.endsWith('.pdf')) {
      mimeType = 'application/pdf';
      metadata = _extractPdf(bytes, fileName);
    } else if (lowerName.endsWith('.docx')) {
      mimeType =
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      metadata = _extractDocx(bytes, fileName);
    } else {
      mimeType = lowerName.endsWith('.md') ? 'text/markdown' : 'text/plain';
      metadata = _extractPlainText(bytes, fileName);
    }

    return ExtractedArtifact(
      primaryFilePath: filePath,
      fileName: fileName,
      mimeType: mimeType,
      fileSizeBytes: bytes.length,
      sha256Hex: sha256Hex,
      sha1Hex: sha1Hex,
      documentMetadata: metadata,
    );
  }

  DocumentMetadata _extractPdf(Uint8List bytes, String fileName) {
    PdfDocument? doc;
    try {
      doc = PdfDocument(inputBytes: bytes);
      final info = doc.documentInformation;
      final pageCount = doc.pages.count;
      final maxPagesToScan = math.min(pageCount, 8);

      final extractor = PdfTextExtractor(doc);
      final extractedText = maxPagesToScan > 0
          ? extractor.extractText(startPageIndex: 0, endPageIndex: maxPagesToScan - 1)
          : '';

      String? title = info.title.trim().isNotEmpty ? info.title.trim() : null;
      if (title == null ||
          title.toLowerCase() == 'untitled' ||
          title.endsWith('.pdf') ||
          title.endsWith('.doc')) {
        title = _inferTitleFromText(extractedText, fileName);
      }

      final author = info.author.trim().isNotEmpty ? info.author.trim() : null;
      final creationDate = info.creationDate.year > 1975
          ? info.creationDate.toIso8601String().split('T').first
          : null;

      return _buildMetadata(
        title: title,
        author: author,
        creationDate: creationDate,
        pageCount: pageCount,
        fullText: extractedText,
      );
    } catch (_) {
      return DocumentMetadata(
        title: _cleanFileStem(fileName),
      );
    } finally {
      doc?.dispose();
    }
  }

  DocumentMetadata _extractDocx(Uint8List bytes, String fileName) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      String fullText = '';
      String? title;
      String? author;
      String? created;

      for (final file in archive) {
        if (file.name == 'word/document.xml' && file.isFile) {
          final xmlStr = utf8.decode(file.content as List<int>, allowMalformed: true);
          final xmlDoc = XmlDocument.parse(xmlStr);
          final paragraphs = xmlDoc.findAllElements('w:p');
          final buffer = StringBuffer();
          for (final pNode in paragraphs) {
            final line = pNode
                .findAllElements('w:t')
                .map((t) => t.innerText)
                .join();
            if (line.trim().isNotEmpty) {
              buffer.writeln(line.trim());
            }
          }
          fullText = buffer.toString();
        } else if (file.name == 'docProps/core.xml' && file.isFile) {
          final xmlStr = utf8.decode(file.content as List<int>, allowMalformed: true);
          final xmlDoc = XmlDocument.parse(xmlStr);
          title = _firstXmlElementText(xmlDoc, 'dc:title');
          author = _firstXmlElementText(xmlDoc, 'dc:creator');
          created = _firstXmlElementText(xmlDoc, 'dcterms:created');
        }
      }

      return _buildMetadata(
        title: (title != null && title.isNotEmpty)
            ? title
            : _inferTitleFromText(fullText, fileName),
        author: author,
        creationDate: created,
        pageCount: null,
        fullText: fullText,
      );
    } catch (_) {
      return DocumentMetadata(title: _cleanFileStem(fileName));
    }
  }

  DocumentMetadata _extractPlainText(Uint8List bytes, String fileName) {
    final text = utf8.decode(bytes, allowMalformed: true);
    String? title;
    for (final line in text.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.startsWith('# ')) {
        title = trimmed.substring(2).trim();
        break;
      }
    }
    title ??= _inferTitleFromText(text, fileName);

    return _buildMetadata(
      title: title,
      author: null,
      creationDate: null,
      pageCount: null,
      fullText: text,
    );
  }

  DocumentMetadata _buildMetadata({
    required String? title,
    required String? author,
    required String? creationDate,
    required int? pageCount,
    required String fullText,
  }) {
    final normalized = fullText.replaceAll(RegExp(r'\s+'), ' ').trim();
    final sample = normalized.length > 1000
        ? '${normalized.substring(0, 1000)}…'
        : normalized;

    final dois = extractDois(fullText);
    final isbns = extractIsbns(fullText);
    final arxivIds = extractArxivIds(fullText);

    // Extract 2–3 distinctive body sentences (45..160 chars) for exact phrase citation lookup
    final sentences = fullText
        .replaceAll('\r', '\n')
        .split(RegExp(r'(?<=[\.\!\?])\s+|\n+'))
        .map((s) => s.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where(
          (s) =>
              s.length >= 45 &&
              s.length <= 160 &&
              !s.toLowerCase().contains('copyright') &&
              !s.toLowerCase().contains('all rights reserved') &&
              RegExp(r'[a-zA-Z]{4,}').allMatches(s).length >= 5,
        )
        .take(3)
        .toList();

    return DocumentMetadata(
      title: title,
      author: author,
      creationDate: creationDate,
      pageCount: pageCount,
      extractedTextSample: sample,
      distinctiveSentences: sentences,
      dois: dois,
      isbns: isbns,
      arxivIds: arxivIds,
    );
  }

  static List<String> extractDois(String text) {
    final set = <String>{};
    for (final m in doiRegex.allMatches(text)) {
      var raw = m.group(1) ?? '';
      raw = raw.replaceAll(RegExp(r'[\.,;\)\]]+$'), '');
      if (raw.length >= 8) {
        set.add(raw);
      }
    }
    return set.take(5).toList();
  }

  static List<String> extractArxivIds(String text) {
    final set = <String>{};
    for (final m in arxivExplicitRegex.allMatches(text)) {
      final id = m.group(1);
      if (id != null && id.isNotEmpty) set.add(id);
    }
    return set.take(5).toList();
  }

  static List<String> extractIsbns(String text) {
    final set = <String>{};
    for (final m in isbnRegex.allMatches(text)) {
      final candidate = (m.group(1) ?? '').replaceAll(RegExp(r'[-\s]'), '');
      if ((candidate.length == 13 &&
              (candidate.startsWith('978') || candidate.startsWith('979'))) ||
          (candidate.length == 10 && _isValidIsbn10(candidate))) {
        set.add(candidate.toUpperCase());
      }
    }
    return set.take(5).toList();
  }

  static bool _isValidIsbn10(String digits) {
    if (digits.length != 10) return false;
    int sum = 0;
    for (int i = 0; i < 9; i++) {
      final code = digits.codeUnitAt(i) - 48;
      if (code < 0 || code > 9) return false;
      sum += (10 - i) * code;
    }
    final last = digits[9].toUpperCase();
    final lastVal = last == 'X' ? 10 : (digits.codeUnitAt(9) - 48);
    if (lastVal < 0 || lastVal > 10) return false;
    sum += lastVal;
    return sum % 11 == 0;
  }

  String? _firstXmlElementText(XmlDocument doc, String tag) {
    final els = doc.findAllElements(tag);
    if (els.isEmpty) return null;
    final txt = els.first.innerText.trim();
    return txt.isEmpty ? null : txt;
  }

  String _inferTitleFromText(String text, String fallbackFileName) {
    for (final line in text.split('\n')) {
      final clean = line.trim();
      if (clean.length >= 8 &&
          clean.length <= 140 &&
          !clean.toLowerCase().startsWith('arxiv:') &&
          !clean.toLowerCase().startsWith('page ')) {
        return clean;
      }
    }
    return _cleanFileStem(fallbackFileName);
  }

  String _cleanFileStem(String fileName) {
    return fileName
        .replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '')
        .replaceAll(RegExp(r'[_\-]+'), ' ')
        .trim();
  }
}
