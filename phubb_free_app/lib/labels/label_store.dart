import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'label_record.dart';

/// On-device store for [LabelRecord]s: one JSON object per line in a file in
/// the app's private support directory. Nothing is sent anywhere; the user
/// can export a CSV from Settings.
///
/// Phase 3 moves this into the drift database; the record format stays.
class LabelStore extends ChangeNotifier {
  /// [file] null keeps records in memory only (web builds, which have no
  /// file system).
  LabelStore(this._file);

  /// Opens the store at its default location and loads existing records.
  static Future<LabelStore> open() async {
    if (kIsWeb) return LabelStore(null);
    final dir = await getApplicationSupportDirectory();
    final store = LabelStore(File('${dir.path}/labels.jsonl'));
    await store.load();
    return store;
  }

  final File? _file;
  final List<LabelRecord> _records = [];

  /// Serialises file writes so appends and clears never interleave.
  Future<void> _io = Future.value();

  List<LabelRecord> get records => List.unmodifiable(_records);

  /// Prompts the user answered (excludes ignored ones).
  int get answeredCount => _records.where((r) => r.answered).length;

  /// Answers that carry a phubbing / not-phubbing label.
  int get labelledCount => _records.where((r) => r.label != null).length;

  Future<void> load() async {
    _records.clear();
    final file = _file;
    if (file != null && await file.exists()) {
      for (final line in await file.readAsLines()) {
        if (line.trim().isEmpty) continue;
        try {
          _records.add(
            LabelRecord.fromJson(jsonDecode(line) as Map<String, Object?>),
          );
        } on Object catch (e) {
          // A torn last line (app killed mid-write) must not lose the rest.
          debugPrint('LabelStore: skipping unreadable line: $e');
        }
      }
    }
    notifyListeners();
  }

  Future<void> add(LabelRecord record) {
    _records.add(record);
    notifyListeners();
    final file = _file;
    if (file == null) return _io;
    return _io = _io.then((_) async {
      await file.parent.create(recursive: true);
      await file.writeAsString(
        '${jsonEncode(record.toJson())}\n',
        mode: FileMode.append,
        flush: true,
      );
    });
  }

  /// Deletes every record (Settings → Delete all my data).
  Future<void> clear() {
    _records.clear();
    notifyListeners();
    final file = _file;
    if (file == null) return _io;
    return _io = _io.then((_) async {
      if (await file.exists()) await file.delete();
    });
  }

  /// Completes when every queued write has reached the file.
  Future<void> flush() => _io;

  String toCsv() => [
    LabelRecord.csvHeader,
    for (final r in _records) r.toCsvRow(),
  ].join('\n');

  /// Writes a CSV copy to [dir] (default: the app's external files folder on
  /// Android, reachable over USB; documents folder elsewhere).
  Future<File> exportCsv({Directory? dir}) async {
    await _io;
    final target =
        dir ??
        (Platform.isAndroid
            ? (await getExternalStorageDirectory() ??
                  await getApplicationDocumentsDirectory())
            : await getApplicationDocumentsDirectory());
    await target.create(recursive: true);
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final out = File(
      '${target.path}/phubb_labels_${stamp.split('.').first}.csv',
    );
    await out.writeAsString('${toCsv()}\n', flush: true);
    return out;
  }
}
