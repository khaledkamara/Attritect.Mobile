/// CSV (RFC 4180) as the C# packages write and read it, so files move between phone and server.
library;

/// Starts with a byte-order mark, so Excel opens Arabic text correctly.
String writeCsv(Iterable<List<Object?>> rows) => '\uFEFF${rows.map((row) => '${row.map(_cell).join(',')}\r\n').join()}';

/// Text a spreadsheet would run as a formula gets an apostrophe in front. Numbers are written as they are.
String _cell(Object? value) {
  var text = '${value ?? ''}';
  if (value is String && _formula.hasMatch(text)) text = "'$text";
  return text.contains(RegExp('[,"\r\n]')) || text != text.trim() ? '"${text.replaceAll('"', '""')}"' : text;
}

final _formula = RegExp('^[=+@\t\r-]');
final _written = RegExp("^'[=+@\t\r-]");

/// The rows that aren't empty, each with its line in the file. Finds the separator itself: comma, semicolon or tab.
List<(int line, List<String> values)> readCsv(String text) {
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  final head = text.split('\n').first.replaceAll(RegExp('"[^"]*"'), '');
  int count(String separator) => separator.allMatches(head).length;
  final separator = [',', ';', '\t'].reduce((a, b) => count(b) > count(a) ? b : a);

  final rows = <(int, List<String>)>[];
  var values = <String>[], cell = StringBuffer(), quoted = false, line = 1, start = 1;
  void endCell() {
    final value = cell.toString();
    values.add(_written.hasMatch(value) ? value.substring(1) : value);
    cell = StringBuffer();
  }

  void endRow() {
    endCell();
    if (values.any((v) => v.trim().isNotEmpty)) rows.add((start, values));
    values = [];
    start = line;
  }

  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c == '\n') line++;
    if (quoted) {
      if (c != '"') {
        cell.write(c);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        cell.write(text[++i]);
      } else {
        quoted = false;
      }
    } else if (c == '"' && cell.isEmpty) {
      quoted = true;
    } else if (c == separator) {
      endCell();
    } else if (c == '\n') {
      endRow();
    } else if (c != '\r') {
      cell.write(c);
    }
  }
  endRow();
  return rows;
}
