class ParsedSheet {
  const ParsedSheet({
    required this.name,
    required this.rows,
    required this.maxColumns,
  });

  final String name;
  final List<List<String>> rows;
  final int maxColumns;
}

class ParsedSpreadsheet {
  const ParsedSpreadsheet({
    required this.sheets,
  });

  final List<ParsedSheet> sheets;
}
