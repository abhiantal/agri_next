// lib/ai_services/utils/ai_markdown_cleaner.dart
// NOVA AI CLEAN MARKDOWN FORMATTER - CHATGPT-STYLE CLEAN CLIPBOARD & DISPLAY

/// Utility to transform raw AI responses (including markdown tables, stray HTML tags, and <br>)
/// into clean, readable text formatted like ChatGPT output.
class AiMarkdownCleaner {
  /// Transforms raw AI response into clean, natural human language.
  /// Strips reasoning/thought chains, normalizes HTML entities and stray tags,
  /// converts complex pipe tables into readable bullet points with bold titles,
  /// and produces polished paragraphs.
  static String clean(String text) => formatForClipboard(text);

  /// Cleans a list of strings (e.g. recommendations, strengths, achievements)
  static List<String> cleanList(List<dynamic> items) {
    return items
        .map(
          (e) =>
              clean(e.toString()).replaceAll(RegExp(r'^[•\-\*]\s*'), '').trim(),
        )
        .where((s) => s.isNotEmpty)
        .toList();
  }

  /// Transforms raw AI text for clipboard copying or clean reading
  static String formatForClipboard(String text) {
    if (text.trim().isEmpty) return '';

    // 1. Remove thinking / reasoning blocks (closed and unclosed)
    String cleaned = text
        .replaceAll(
          RegExp(r'<think>[\s\S]*?<\/think>', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'<thought>[\s\S]*?<\/thought>', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'<reasoning>[\s\S]*?<\/reasoning>', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'<details>[\s\S]*?<\/details>', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'Thinking Process:[\s\S]*?\n\n', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'Thought Process:[\s\S]*?\n\n', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(
            r'<(?:think|thought|reasoning)>[\s\S]*$',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');

    cleaned = cleaned.trim();

    // Unwrap entire document wrapped in markdown code blocks: ```markdown ... ```
    if ((cleaned.startsWith('```markdown\n') || cleaned.startsWith('```\n')) &&
        cleaned.endsWith('```')) {
      final firstNewline = cleaned.indexOf('\n');
      final lastFence = cleaned.lastIndexOf('```');
      if (firstNewline != -1 && lastFence > firstNewline) {
        cleaned = cleaned.substring(firstNewline + 1, lastFence).trim();
      }
    }

    // Strip common AI meta-announcement prefixes
    cleaned = cleaned
        .replaceFirst(
          RegExp(
            r'^(?:Here(?:\x27s| is) (?:the|your) (?:response|answer|summary|breakdown|feedback|caption|suggestion):\s*)',
            caseSensitive: false,
          ),
          '',
        )
        .trim();

    final rawLines = cleaned.split('\n');
    final resultLines = <String>[];

    List<String>? tableHeaders;
    bool inTable = false;
    bool inCodeBlock = false;

    for (int i = 0; i < rawLines.length; i++) {
      final line = rawLines[i].trim();

      // Track code blocks (do not parse tables inside code blocks)
      if (line.startsWith('```')) {
        inCodeBlock = !inCodeBlock;
        resultLines.add(rawLines[i]);
        continue;
      }

      if (inCodeBlock) {
        resultLines.add(rawLines[i]);
        continue;
      }

      // Check if line is a table separator: |---|---| or |:---|:---|
      if (line.startsWith('|') &&
          RegExp(r'^\|[\s\-:]+(\|[\s\-:]+)+\|$').hasMatch(line)) {
        inTable = true;
        continue;
      }

      // Check if line is a table row: | Cell 1 | Cell 2 |
      if (line.startsWith('|') && line.endsWith('|') && line.length > 2) {
        final cleanLine = line
            .replaceAll('&nbsp;', ' ')
            .replaceAll('&amp;', '&')
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .replaceAll('&quot;', '"')
            .replaceAll('&#39;', "'");

        final rawCells = cleanLine.split('|').map((c) => c.trim()).toList();

        // Remove outer empty strings produced by leading and trailing pipes
        final cells = <String>[];
        for (int c = 1; c < rawCells.length - 1; c++) {
          cells.add(rawCells[c]);
        }

        if (cells.isNotEmpty) {
          // If we haven't found headers yet and the next line is a separator, this is the header row
          if (!inTable && tableHeaders == null) {
            if (i + 1 < rawLines.length &&
                rawLines[i + 1].trim().startsWith('|') &&
                RegExp(
                  r'^\|[\s\-:]+(\|[\s\-:]+)+\|$',
                ).hasMatch(rawLines[i + 1].trim())) {
              tableHeaders = cells.map((h) => _cleanHeaderName(h)).toList();
              continue;
            }
          }

          // Format table row with headers
          if (tableHeaders != null &&
              tableHeaders.length == cells.length &&
              cells.length >= 2) {
            final first = _cleanCellText(cells[0]);
            final buffer = StringBuffer();
            if (first.isNotEmpty) {
              buffer.writeln('• $first');
            }
            for (int c = 1; c < cells.length; c++) {
              final headerName = tableHeaders[c];
              final cellVal = _cleanCellMultiline(cells[c]);
              if (cellVal.isNotEmpty) {
                buffer.writeln('  - $headerName: $cellVal');
              }
            }
            final out = buffer.toString().trimRight();
            if (out.isNotEmpty) {
              resultLines.add(out);
            }
          } else {
            // Fallback row without matching header count
            final cleanedCells = cells.map((c) => _cleanCellText(c)).toList();
            if (cleanedCells.length >= 2) {
              final first = cleanedCells[0];
              final rest = cleanedCells
                  .sublist(1)
                  .where((s) => s.isNotEmpty)
                  .join(' — ');
              if (first.isNotEmpty && rest.isNotEmpty) {
                resultLines.add('• $first: $rest');
              } else if (first.isNotEmpty) {
                resultLines.add('• $first');
              } else if (rest.isNotEmpty) {
                resultLines.add('  - $rest');
              }
            } else if (cleanedCells.isNotEmpty && cleanedCells[0].isNotEmpty) {
              resultLines.add('• ${cleanedCells[0]}');
            }
          }
          continue;
        }
      } else {
        // Line does not match table row; reset table parsing state
        inTable = false;
        tableHeaders = null;
      }

      // Normal text line: clean HTML tags and entities
      String normalLine = rawLines[i]
          .replaceAll(RegExp(r'<br\s*\/?>', caseSensitive: false), '\n')
          .replaceAll(
            RegExp(
              r'<\/?(?:p|div|span|strong|b|em|i|u|font|small|pre|code)[^>]*>',
              caseSensitive: false,
            ),
            '',
          )
          .replaceAll('&nbsp;', ' ')
          .replaceAll('&amp;', '&')
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"')
          .replaceAll('&#39;', "'")
          .replaceAll('&apos;', "'");

      resultLines.add(normalLine);
    }

    // Collapse multiple blank lines into at most one blank line
    return resultLines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  static String _cleanHeaderName(String header) {
    return header
        .replaceAll(RegExp(r'\*\*|__'), '')
        .replaceAll(RegExp(r'<br\s*\/?>', caseSensitive: false), ' ')
        .replaceAll(
          RegExp(
            r'<\/?(?:p|div|span|strong|b|em|i)[^>]*>',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
  }

  static String _cleanCellText(String cell) {
    return cell
        .replaceAll(RegExp(r'<br\s*\/?>', caseSensitive: false), ', ')
        .replaceAll(
          RegExp(
            r'<\/?(?:p|div|span|strong|b|em|i)[^>]*>',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
  }

  static String _cleanCellMultiline(String cell) {
    final parts = cell
        .split(RegExp(r'<br\s*\/?>', caseSensitive: false))
        .map(
          (p) => p
              .replaceAll(
                RegExp(
                  r'<\/?(?:p|div|span|strong|b|em|i)[^>]*>',
                  caseSensitive: false,
                ),
                '',
              )
              .trim(),
        )
        .where((p) => p.isNotEmpty)
        .toList();

    if (parts.isEmpty) return '';
    if (parts.length == 1) return parts.first;

    final buffer = StringBuffer();
    for (int i = 0; i < parts.length; i++) {
      if (i == 0) {
        buffer.writeln(parts[i]);
      } else {
        buffer.writeln('    ${parts[i]}');
      }
    }
    return buffer.toString().trimRight();
  }
}
