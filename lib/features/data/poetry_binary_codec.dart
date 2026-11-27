import '../domain/poetry_repository.dart';
import '../domain/poetry_item.dart';
import 'dart:convert';
import 'dart:typed_data';

import '../domain/poetry_query.dart';

class PoetrySelection implements PoetryItems {
  const PoetrySelection._(this._catalog, this.order, this._recordIndexes);

  final PoetryCatalog _catalog;
  final PoetryOrder order;
  final Uint32List? _recordIndexes;

  @override
  int get length => _recordIndexes?.length ?? _catalog.length;

  @override
  PoetryItem itemAt(int position) {
    RangeError.checkValidIndex(position, this, 'position', length);
    final recordIndex =
        _recordIndexes?[position] ?? _catalog._recordIndexAt(position, order);
    return _catalog._itemAtRecord(recordIndex);
  }
}

/// Lazy, indexed view over the on-device poetry resource.
///
/// The catalog retains compact bytes and integer indexes. [PoetryItem] objects
/// are decoded only when a visible row or detail page asks for one. A bounded
/// LRU cache prevents scrolling from recreating recently viewed records without
/// allowing the full library to become a permanent object graph.
class PoetryCatalog implements PoetryLibrary {
  PoetryCatalog._({
    required ByteData data,
    required List<String> sharedStrings,
    required Uint32List recordOffsets,
    required Uint32List ascendingRecordIndexes,
    required int recordsStart,
    Uint32List? subsetIndexes,
    Uint32List? subsetAscendingIndexes,
    Map<int, PoetryItem>? cache,
    Map<String, String> duplicateListings = const {},
    Map<String, String> reviewedDuplicateListings = const {},
    String Function(String)? normalizeDuplicateText,
  })  : _data = data,
        _sharedStrings = sharedStrings,
        _recordOffsets = recordOffsets,
        _ascendingRecordIndexes = ascendingRecordIndexes,
        _recordsStart = recordsStart,
        _subsetIndexes = subsetIndexes,
        _subsetAscendingIndexes = subsetAscendingIndexes,
        _duplicateListings = duplicateListings,
        _reviewedDuplicateListings = reviewedDuplicateListings,
        _normalizeDuplicateText = normalizeDuplicateText,
        _cache = cache ?? <int, PoetryItem>{};

  static const _cacheLimit = 256;

  final ByteData _data;
  final List<String> _sharedStrings;
  final Uint32List _recordOffsets;
  final Uint32List _ascendingRecordIndexes;
  final int _recordsStart;
  final Uint32List? _subsetIndexes;
  final Uint32List? _subsetAscendingIndexes;
  final Map<int, PoetryItem> _cache;
  final Map<String, String> _duplicateListings;
  final Map<String, String> _reviewedDuplicateListings;
  final String Function(String)? _normalizeDuplicateText;

  static final _reviewedPunctuation =
      RegExp(r'[\s，。！？、；：…·—（）《》〈〉“”‘’,.!?;:()\[\]<>]+');

  late final Map<int, List<int>> _reviewedAliases = _resolveReviewedAliases();

  // Keep the membership and ID indexes intact for existing links.
  late final Set<int> _hiddenListings = {
    for (final entry in _duplicateListings.entries)
      if (_duplicateRecordIndex(entry.key, entry.value) case final index?)
        index,
    for (final aliases in _reviewedAliases.values) ...aliases,
  };

  Map<int, List<int>> _resolveReviewedAliases() {
    final aliases = <int, List<int>>{};
    for (final entry in _reviewedDuplicateListings.entries) {
      if (_duplicateListings.containsKey(entry.key)) continue;
      final index = _duplicateRecordIndex(entry.key, entry.value, reviewed: true);
      final preferred = _findRecordIndex(entry.value);
      if (index != null && preferred != null) {
        (aliases[preferred] ??= []).add(index);
      }
    }
    return aliases;
  }
  late final Uint32List? _listedRandom = _hiddenListings.isEmpty
      ? _subsetIndexes
      : Uint32List.fromList([
          for (var i = 0;
              i < (_subsetIndexes?.length ?? _recordOffsets.length - 1);
              i++)
            if (!_hiddenListings.contains(_subsetIndexes?[i] ?? i))
              _subsetIndexes?[i] ?? i,
        ]);
  late final Uint32List _listedAscending = _hiddenListings.isEmpty
      ? _subsetAscendingIndexes ?? _ascendingRecordIndexes
      : Uint32List.fromList([
          for (final index
              in _subsetAscendingIndexes ?? _ascendingRecordIndexes)
            if (!_hiddenListings.contains(index)) index,
        ]);

  @override
  int get length => _listedRandom?.length ?? _recordOffsets.length - 1;

  /// Shares the binary records with a compact membership index for the default library.
  PoetryCatalog subset(ByteData index) {
    if (_subsetIndexes != null) {
      throw StateError('只能从完整诗词库创建默认库视图');
    }
    final reader = _BinaryReader(index)
      ..expectBytes(PoetryBinaryCodec.subsetSignature);
    final total = reader.readUint32();
    final selected = reader.readUint32();
    if (total != _recordOffsets.length - 1 ||
        reader.remaining != (total + 7) >> 3 ||
        selected > total) {
      throw const FormatException('默认诗词库索引与全量资源不匹配');
    }
    final random = Uint32List(selected);
    final selectedFlags = Uint8List(total);
    var count = 0;
    for (var record = 0; record < total; record++) {
      final byte = index.getUint8(reader.offset + (record >> 3));
      if (byte & (1 << (record & 7)) == 0) continue;
      if (count >= selected) throw const FormatException('默认诗词库索引数量无效');
      random[count++] = record;
      selectedFlags[record] = 1;
    }
    if (count != selected) throw const FormatException('默认诗词库索引数量无效');
    if (total & 7 != 0 &&
        index.getUint8(index.lengthInBytes - 1) >> (total & 7) != 0) {
      throw const FormatException('默认诗词库索引包含无效的尾部数据');
    }
    final ascending = Uint32List(selected);
    count = 0;
    for (final record in _ascendingRecordIndexes) {
      if (selectedFlags[record] != 0) ascending[count++] = record;
    }
    return PoetryCatalog._(
      data: _data,
      sharedStrings: _sharedStrings,
      recordOffsets: _recordOffsets,
      ascendingRecordIndexes: _ascendingRecordIndexes,
      recordsStart: _recordsStart,
      subsetIndexes: random,
      subsetAscendingIndexes: ascending,
      cache: _cache,
      duplicateListings: _duplicateListings,
      reviewedDuplicateListings: _reviewedDuplicateListings,
      normalizeDuplicateText: _normalizeDuplicateText,
    );
  }

  @override
  PoetrySelection select(PoetryQuery query) {
    if (!query.hasFilters) {
      return PoetrySelection._(this, query.order, null);
    }
    final matches = Uint32List(length);
    final textBytes = query.text.isEmpty ? null : utf8.encode(query.text);
    var matchCount = 0;
    for (var position = 0; position < length; position++) {
      final recordIndex = _recordIndexAt(position, query.order);
      if (_matchesListing(recordIndex, query, textBytes)) {
        matches[matchCount++] = recordIndex;
      }
    }
    return PoetrySelection._(
      this,
      query.order,
      Uint32List.sublistView(matches, 0, matchCount),
    );
  }

  @override
  Future<PoetrySelection?> selectAsync(
    PoetryQuery query, {
    int chunkSize = 4096,
    bool Function()? isCancelled,
  }) async {
    if (isCancelled?.call() ?? false) return null;
    if (!query.hasFilters) {
      return PoetrySelection._(this, query.order, null);
    }
    final matches = Uint32List(length);
    final textBytes = query.text.isEmpty ? null : utf8.encode(query.text);
    var matchCount = 0;
    for (var position = 0; position < length; position++) {
      final recordIndex = _recordIndexAt(position, query.order);
      if (_matchesListing(recordIndex, query, textBytes)) {
        matches[matchCount++] = recordIndex;
      }
      if (position > 0 && position % chunkSize == 0) {
        await Future<void>.delayed(Duration.zero);
        if (isCancelled?.call() ?? false) return null;
      }
    }
    return PoetrySelection._(
      this,
      query.order,
      Uint32List.sublistView(matches, 0, matchCount),
    );
  }

  int _recordIndexAt(int position, PoetryOrder order) {
    RangeError.checkValidIndex(position, this, 'position', length);
    return switch (order) {
      PoetryOrder.random => _listedRandom?[position] ?? position,
      PoetryOrder.ascending => _listedAscending[position],
      PoetryOrder.descending => _listedAscending[length - position - 1],
    };
  }

  PoetryItem itemAt(int position) =>
      _itemAtRecord(_recordIndexAt(position, PoetryOrder.random));

  PoetryItem _itemAtRecord(int recordIndex) {
    RangeError.checkValidIndex(
        recordIndex, this, 'recordIndex', _recordOffsets.length - 1);
    final cached = _cache.remove(recordIndex);
    if (cached != null) {
      _cache[recordIndex] = cached;
      return cached;
    }
    final reader = _recordReader(recordIndex);
    final sequence = reader.readUint32();
    final shuffleKey = reader.readUint32();
    final author = _shared(reader.readUint32());
    reader.readUint32(); // normalized author, used only by filtering
    final dynasty = _shared(reader.readUint32());
    final form = _shared(reader.readUint32());
    final style = _shared(reader.readUint32());
    final theme = _shared(reader.readUint32());
    final emotion = _shared(reader.readUint32());
    final sourceId = _shared(reader.readUint32());
    final item = PoetryItem(
      id: reader.readString(),
      title: reader.readString(),
      searchText: reader.readString(),
      content: reader.readString(),
      notes: reader.readString(),
      translation: reader.readString(),
      appreciation: reader.readString(),
      author: author,
      dynasty: dynasty,
      form: form,
      style: style,
      theme: theme,
      emotion: emotion,
      sourceId: sourceId,
      shuffleKey: shuffleKey,
      sequence: sequence,
    );
    reader.expectEnd();
    _cache[recordIndex] = item;
    if (_cache.length > _cacheLimit) _cache.remove(_cache.keys.first);
    return item;
  }

  @override
  PoetryItem? findById(String id) {
    final index = _findRecordIndex(id);
    return index == null ? null : _itemAtRecord(index);
  }

  int? _duplicateRecordIndex(String duplicateId, String preferredId,
      {bool reviewed = false}) {
    if (duplicateId == preferredId ||
        _duplicateListings.containsKey(preferredId) ||
        _reviewedDuplicateListings.containsKey(preferredId)) {
      return null;
    }
    final duplicateIndex = _findRecordIndex(duplicateId);
    final preferred = findById(preferredId);
    if (duplicateIndex == null || preferred == null) return null;
    final duplicate = _itemAtRecord(duplicateIndex);
    final normalize = _normalizeDuplicateText;
    bool sameText(String a, String b) {
      if (a == b) return true;
      final left = normalize?.call(a) ?? a;
      final right = normalize?.call(b) ?? b;
      if (reviewed) {
        return left.replaceAll(_reviewedPunctuation, '') ==
            right.replaceAll(_reviewedPunctuation, '');
      }
      return left == right;
    }
    return sameText(duplicate.title, preferred.title) &&
            sameText(duplicate.author, preferred.author) &&
            duplicate.dynasty == preferred.dynasty &&
            sameText(duplicate.content, preferred.content) &&
            (reviewed ||
                (duplicate.form == preferred.form &&
                    duplicate.style == preferred.style &&
                    duplicate.theme == preferred.theme &&
                    duplicate.emotion == preferred.emotion)) &&
            (duplicate.notes.isEmpty || duplicate.notes == preferred.notes) &&
            (duplicate.translation.isEmpty ||
                duplicate.translation == preferred.translation) &&
            (duplicate.appreciation.isEmpty ||
                duplicate.appreciation == preferred.appreciation)
        ? duplicateIndex
        : null;
  }

  int? _findRecordIndex(String id) {
    final separator = id.lastIndexOf('-');
    final sequence =
        separator < 0 ? null : int.tryParse(id.substring(separator + 1));
    if (sequence == null) return null;
    var low = 0;
    final ascending = _subsetAscendingIndexes ?? _ascendingRecordIndexes;
    var high = ascending.length - 1;
    while (low <= high) {
      final middle = (low + high) >> 1;
      final recordIndex = ascending[middle];
      final candidate = _sequenceAt(recordIndex);
      if (candidate == sequence) {
        final item = _itemAtRecord(recordIndex);
        return item.id == id ? recordIndex : null;
      }
      if (candidate < sequence) {
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
    return null;
  }

  bool _matchesListing(int recordIndex, PoetryQuery query, List<int>? textBytes) {
    if (_matches(recordIndex, query, textBytes)) return true;
    final aliases = _reviewedAliases[recordIndex];
    if (aliases == null) return false;
    return aliases.any((alias) =>
        _matches(alias, query, textBytes, translationRecord: recordIndex));
  }

  bool _matches(int recordIndex, PoetryQuery query, List<int>? textBytes,
      {int? translationRecord}) {
    final reader = _recordReader(recordIndex)..skipUint32(2);
    reader.readUint32(); // display author
    final author = _shared(reader.readUint32());
    if (query.author.isNotEmpty) {
      if (query.exactAuthor
          ? author != query.author
          : !author.contains(query.author)) {
        return false;
      }
    }
    if (!_matchesShared(reader, query.dynasty) ||
        !_matchesShared(reader, query.form) ||
        !_matchesShared(reader, query.style) ||
        !_matchesShared(reader, query.theme) ||
        !_matchesShared(reader, query.emotion)) {
      return false;
    }
    reader.skipUint32(); // source ID
    reader.skipString(); // ID
    reader.skipString(); // title
    if (textBytes != null && !reader.stringContainsBytes(textBytes)) {
      return false;
    }
    if (!query.translatedOnly) return true;
    if (translationRecord != null) {
      return _itemAtRecord(translationRecord).translation.isNotEmpty;
    }
    if (textBytes == null) reader.skipString(); // search text
    reader.skipString(); // content
    reader.skipString(); // notes
    return reader.hasNonEmptyString();
  }

  bool _matchesShared(_BinaryReader reader, String expected) {
    if (expected.isEmpty) {
      reader.skipUint32();
      return true;
    }
    return _shared(reader.readUint32()) == expected;
  }

  int _sequenceAt(int recordIndex) => _data.getUint32(
        _recordsStart + _recordOffsets[recordIndex],
        Endian.little,
      );

  String _shared(int index) {
    if (index >= _sharedStrings.length) {
      throw const FormatException('诗词资源包含无效的共享字符串索引');
    }
    return _sharedStrings[index];
  }

  _BinaryReader _recordReader(int recordIndex) => _BinaryReader(
        _data,
        start: _recordsStart + _recordOffsets[recordIndex],
        end: _recordsStart + _recordOffsets[recordIndex + 1],
      );
}

/// Reader for version 2 of the Five-Flavor poetry binary format.
abstract final class PoetryBinaryCodec {
  static const subsetSignature = <int>[
    0x57,
    0x55,
    0x57,
    0x45,
    0x53,
    0x55,
    0x42,
    0x31
  ];
  static const signature = <int>[
    0x57,
    0x55,
    0x57,
    0x45,
    0x49,
    0x50,
    0x4f,
    0x32
  ];

  static PoetryCatalog open(ByteData data,
      {Map<String, String> duplicateListings = const {},
      Map<String, String> reviewedDuplicateListings = const {},
      String Function(String)? normalizeDuplicateText}) {
    final reader = _BinaryReader(data);
    reader.expectBytes(signature);
    final itemCount = reader.readUint32();
    final sharedStrings = List<String>.generate(
      reader.readUint32(),
      (_) => reader.readString(),
      growable: false,
    );
    final offsets = Uint32List(itemCount + 1);
    for (var index = 0; index < offsets.length; index++) {
      offsets[index] = reader.readUint32();
      if (index > 0 && offsets[index] < offsets[index - 1]) {
        throw const FormatException('诗词资源记录偏移顺序无效');
      }
    }
    final ascendingCount = reader.readUint32();
    if (ascendingCount != itemCount) {
      throw const FormatException('诗词资源顺序索引数量不匹配');
    }
    final ascending = Uint32List(itemCount);
    final seen = Uint8List(itemCount);
    for (var index = 0; index < ascending.length; index++) {
      final recordIndex = reader.readUint32();
      if (recordIndex >= itemCount || seen[recordIndex] != 0) {
        throw const FormatException('诗词资源顺序索引无效');
      }
      ascending[index] = recordIndex;
      seen[recordIndex] = 1;
    }
    if (offsets.last != reader.remaining) {
      throw const FormatException('诗词资源记录区长度不匹配');
    }
    return PoetryCatalog._(
      data: data,
      sharedStrings: sharedStrings,
      recordOffsets: offsets,
      ascendingRecordIndexes: ascending,
      recordsStart: reader.offset,
      duplicateListings: duplicateListings,
      reviewedDuplicateListings: reviewedDuplicateListings,
      normalizeDuplicateText: normalizeDuplicateText,
    );
  }
}

final class _BinaryReader {
  _BinaryReader(this.data, {int start = 0, int? end})
      : _offset = start,
        _end = end ?? data.lengthInBytes;

  final ByteData data;
  final int _end;
  int _offset;

  int get offset => _offset;
  int get remaining => _end - _offset;

  void expectBytes(List<int> expected) {
    _ensureAvailable(expected.length);
    for (final value in expected) {
      if (data.getUint8(_offset++) != value) {
        throw const FormatException('不是有效的五味字典诗词资源');
      }
    }
  }

  int readUint32() {
    _ensureAvailable(4);
    final value = data.getUint32(_offset, Endian.little);
    _offset += 4;
    return value;
  }

  void skipUint32([int count = 1]) {
    final length = count * 4;
    _ensureAvailable(length);
    _offset += length;
  }

  String readString() {
    final length = readUint32();
    _ensureAvailable(length);
    final bytes = data.buffer.asUint8List(data.offsetInBytes + _offset, length);
    _offset += length;
    try {
      return utf8.decode(bytes);
    } on FormatException {
      throw const FormatException('诗词资源包含无效的 UTF-8 文本');
    }
  }

  void skipString() {
    final length = readUint32();
    _ensureAvailable(length);
    _offset += length;
  }

  bool hasNonEmptyString() {
    final length = readUint32();
    _ensureAvailable(length);
    _offset += length;
    return length != 0;
  }

  bool stringContainsBytes(List<int> needle) {
    final length = readUint32();
    _ensureAvailable(length);
    final bytes = data.buffer.asUint8List(data.offsetInBytes + _offset, length);
    _offset += length;
    if (needle.isEmpty) return true;
    final last = length - needle.length;
    for (var position = bytes.indexOf(needle.first);
        position >= 0 && position <= last;
        position = bytes.indexOf(needle.first, position + 1)) {
      var matched = true;
      for (var part = 1; part < needle.length; part++) {
        if (bytes[position + part] != needle[part]) {
          matched = false;
          break;
        }
      }
      if (matched) return true;
    }
    return false;
  }

  void expectEnd() {
    if (_offset != _end) {
      throw const FormatException('诗词记录尾部包含未识别数据');
    }
  }

  void _ensureAvailable(int length) {
    if (length < 0 || _offset + length > _end) {
      throw const FormatException('诗词资源已截断');
    }
  }
}
