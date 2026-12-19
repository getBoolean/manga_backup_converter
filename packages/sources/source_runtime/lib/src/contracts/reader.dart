import 'package:meta/meta.dart';
import 'package:source_runtime/src/contracts/cancellation.dart';
import 'package:source_runtime/src/contracts/identity.dart';
import 'package:source_runtime/src/contracts/outcome.dart';
import 'package:source_runtime/src/contracts/source.dart';

/// How a source's catalog is browsed without a free-text search query.
enum BrowseMode { popular, latest, listing }

/// One filter selection supplied to [BrowseRequest] or a filtered search.
@immutable
final class FilterValue {
  const FilterValue({required this.id, required this.value});

  factory FilterValue.fromJson(Map<String, Object?> json) =>
      FilterValue(id: json['id']! as String, value: json['value']);

  final String id;
  final Object? value;

  Map<String, Object?> toJson() => <String, Object?>{'id': id, 'value': value};
}

/// Input to [ReaderSourceSession.browse].
@immutable
final class BrowseRequest {
  const BrowseRequest({
    required this.mode,
    this.listingId,
    this.cursor,
    this.filters = const <FilterValue>[],
  });

  factory BrowseRequest.fromJson(Map<String, Object?> json) => BrowseRequest(
    mode: BrowseMode.values.byName(json['mode']! as String),
    listingId: json['listingId'] as String?,
    cursor: json['cursor'] as String?,
    filters: <FilterValue>[
      for (final Object? f in json['filters'] as List<Object?>? ?? const <Object?>[])
        FilterValue.fromJson(f! as Map<String, Object?>),
    ],
  );

  final BrowseMode mode;

  /// Required when [mode] is [BrowseMode.listing].
  final String? listingId;

  /// Opaque pagination token from a previous [SearchPage.nextCursor]; `null` for page 1.
  final String? cursor;

  /// Active filter values.
  final List<FilterValue> filters;

  Map<String, Object?> toJson() => <String, Object?>{
    'mode': mode.name,
    if (listingId != null) 'listingId': listingId,
    if (cursor != null) 'cursor': cursor,
    if (filters.isNotEmpty) 'filters': <Map<String, Object?>>[for (final FilterValue f in filters) f.toJson()],
  };
}

/// A named catalog listing exposed by a source (e.g. Aidoku `Listing` or
/// Paperback `HomeSection`).
@immutable
final class CatalogListing {
  const CatalogListing({required this.id, required this.name});

  factory CatalogListing.fromJson(Map<String, Object?> json) =>
      CatalogListing(id: json['id']! as String, name: json['name']! as String);

  final String id;
  final String name;

  Map<String, Object?> toJson() => <String, Object?>{'id': id, 'name': name};
}

/// Filter descriptor exposed by a source so reader UIs can render native
/// filter controls without ecosystem-specific code.
enum SourceFilterKind { text, toggle, select, multiSelect, sort, group }

@immutable
final class SourceFilterOption {
  const SourceFilterOption({required this.id, required this.label});

  factory SourceFilterOption.fromJson(Map<String, Object?> json) =>
      SourceFilterOption(id: json['id']! as String, label: json['label']! as String);

  final String id;
  final String label;

  Map<String, Object?> toJson() => <String, Object?>{'id': id, 'label': label};
}

@immutable
final class SourceFilterDescriptor {
  const SourceFilterDescriptor({
    required this.id,
    required this.title,
    required this.kind,
    this.options = const <SourceFilterOption>[],
    this.children = const <SourceFilterDescriptor>[],
    this.supportsExclude = false,
  });

  factory SourceFilterDescriptor.fromJson(Map<String, Object?> json) => SourceFilterDescriptor(
    id: json['id']! as String,
    title: json['title']! as String,
    kind: SourceFilterKind.values.byName(json['kind']! as String),
    options: <SourceFilterOption>[
      for (final Object? o in json['options'] as List<Object?>? ?? const <Object?>[])
        SourceFilterOption.fromJson(o! as Map<String, Object?>),
    ],
    children: <SourceFilterDescriptor>[
      for (final Object? c in json['children'] as List<Object?>? ?? const <Object?>[])
        SourceFilterDescriptor.fromJson(c! as Map<String, Object?>),
    ],
    supportsExclude: json['supportsExclude'] as bool? ?? false,
  );

  final String id;
  final String title;
  final SourceFilterKind kind;
  final List<SourceFilterOption> options;
  final List<SourceFilterDescriptor> children;
  final bool supportsExclude;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'kind': kind.name,
    if (options.isNotEmpty) 'options': <Map<String, Object?>>[for (final SourceFilterOption o in options) o.toJson()],
    if (children.isNotEmpty)
      'children': <Map<String, Object?>>[for (final SourceFilterDescriptor c in children) c.toJson()],
    if (supportsExclude) 'supportsExclude': true,
  };
}

/// One page in a manga chapter, carrying either an [imageUrl] (with optional
/// HTTP [headers]), inline [base64Data], or plain [text].
@immutable
final class ChapterPage {
  const ChapterPage({
    required this.index,
    this.imageUrl,
    this.base64Data,
    this.text,
    this.headers = const <String, String>{},
  });

  factory ChapterPage.fromJson(Map<String, Object?> json) => ChapterPage(
    index: json['index']! as int,
    imageUrl: json['imageUrl'] as String?,
    base64Data: json['base64Data'] as String?,
    text: json['text'] as String?,
    headers: <String, String>{
      for (final MapEntry<String, Object?> e
          in (json['headers'] as Map<String, Object?>? ?? const <String, Object?>{}).entries)
        if (e.value is String) e.key: e.value! as String,
    },
  );

  final int index;
  final String? imageUrl;
  final String? base64Data;
  final String? text;
  final Map<String, String> headers;

  Map<String, Object?> toJson() => <String, Object?>{
    'index': index,
    if (imageUrl != null) 'imageUrl': imageUrl,
    if (base64Data != null) 'base64Data': base64Data,
    if (text != null) 'text': text,
    if (headers.isNotEmpty) 'headers': headers,
  };
}

/// The ordered pages of a chapter.
@immutable
final class ChapterPageList {
  ChapterPageList({required List<ChapterPage> pages, this.warnings = const <String>[]})
    : pages = List<ChapterPage>.unmodifiable(pages);

  final List<ChapterPage> pages;
  final List<String> warnings;
}

/// Reader-capable extension of [SourceSession] exposing catalog browsing,
/// filter discovery, and chapter page fetching for manga reader apps.
///
/// Check [SourceCapabilities.supports] for [SourceOperation.browse],
/// [SourceOperation.filters], and [SourceOperation.chapterPages]; unsupported
/// operations return a typed [CapabilityUnavailableFailure].
abstract interface class ReaderSourceSession implements SourceSession {
  /// Browses popular, latest, or a named [CatalogListing] from this source.
  Future<SourceOutcome<SearchPage>> browse(BrowseRequest request, {CancellationToken? cancel});

  /// Lists named catalog listings exposed by this source.
  Future<SourceOutcome<List<CatalogListing>>> fetchListings({CancellationToken? cancel});

  /// Discovers the source's filter schema.
  Future<SourceOutcome<List<SourceFilterDescriptor>>> fetchFilters({CancellationToken? cancel});

  /// Fetches the ordered page list (and per-image headers) for [chapter] of [manga].
  Future<SourceOutcome<ChapterPageList>> fetchChapterPages(
    NativeMangaRef manga,
    NativeChapter chapter, {
    CancellationToken? cancel,
  });
}
