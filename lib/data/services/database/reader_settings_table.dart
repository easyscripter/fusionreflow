import 'package:drift/drift.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';

/// Maps an [Enum] to its integer index in SQLite, falling back to [fallback]
/// when a stored index is out of range (e.g. corrupt database row).
class SafeEnumConverter<T extends Enum> extends TypeConverter<T, int> {
  const new(this.values, this.fallback);

  final List<T> values;
  final T fallback;

  @override
  T fromSql(int fromDb) {
    if (fromDb < 0 || fromDb >= values.length) return fallback;
    return values[fromDb];
  }

  @override
  int toSql(T value) => value.index;
}

/// Single-row table (`id = 0`) storing [ReaderSettings] (schema v4).
@DataClassName('ReaderSettingsRow')
class ReaderSettingsTable extends Table {
  IntColumn get id => integer().withDefault(const Constant(0))();
  IntColumn get theme => integer()
      .map(const SafeEnumConverter(ReaderTheme.values, ReaderTheme.system))
      .withDefault(const Constant(0))();
  IntColumn get font => integer()
      .map(const SafeEnumConverter(ReaderFont.values, ReaderFont.literata))
      .withDefault(const Constant(0))();
  IntColumn get fontSize => integer().withDefault(const Constant(18))();
  RealColumn get lineHeight => real().withDefault(const Constant(1.5))();
  IntColumn get margin => integer()
      .map(const SafeEnumConverter(ReaderMargin.values, ReaderMargin.medium))
      .withDefault(const Constant(1))();
  BoolColumn get justify => boolean().withDefault(const Constant(true))();
  BoolColumn get hyphenate => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
