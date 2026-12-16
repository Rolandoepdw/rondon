/// Normalizes legacy schedule exceptions to the current v9 invariants:
/// one row per exact date/scope and no template-specific rows alongside a
/// global exception for the same date. The first row for each kept scope wins,
/// so callers should pass rows in their original order (rowid/JSON order).
List<Map<String, Object?>> normalizeScheduleExceptionRows(
  Iterable<Map<String, Object?>> rows,
) {
  final input = rows.toList(growable: false);
  final datesWithGlobal = <String>{};
  for (final row in input) {
    final date = row['date'];
    if (date is String && row['shift_template_id'] == null) {
      datesWithGlobal.add(date);
    }
  }

  final seenScopes = <String>{};
  final kept = <Map<String, Object?>>[];
  for (final row in input) {
    final date = row['date'];
    if (date is! String) {
      kept.add(row);
      continue;
    }
    final templateId = row['shift_template_id'];
    if (templateId != null && datesWithGlobal.contains(date)) continue;
    final scope = templateId == null ? '*' : templateId.toString();
    if (seenScopes.add('$date\u0000$scope')) kept.add(row);
  }
  return kept;
}
