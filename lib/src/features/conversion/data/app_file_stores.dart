import 'package:source_loaders/source_loaders.dart';

export 'package:source_loaders/source_loaders.dart' show FileConversionOutput, FileJournalStore, writeFileAtomically;

/// Writes [bytes] to [path] atomically (alias for [writeFileAtomically]).
Future<void> writeAppFileAtomically(String path, List<int> bytes) => writeFileAtomically(path, bytes);

/// App-local publication of a conversion's output (alias for [FileConversionOutput]).
typedef AppFileConversionOutput = FileConversionOutput;

/// App-local JSON conversion journal (alias for [FileJournalStore]).
typedef AppFileJournalStore = FileJournalStore;
