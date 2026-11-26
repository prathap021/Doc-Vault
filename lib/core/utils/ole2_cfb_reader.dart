import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

abstract class _ByteSource {
  int get length;
  Uint8List readAt(int offset, int count);
}

final class _MemoryByteSource implements _ByteSource {
  _MemoryByteSource(this._bytes);

  final Uint8List _bytes;

  @override
  int get length => _bytes.length;

  @override
  Uint8List readAt(int offset, int count) {
    if (offset < 0 || offset >= _bytes.length || count <= 0) {
      return Uint8List(0);
    }
    final end = min(offset + count, _bytes.length);
    return Uint8List.sublistView(_bytes, offset, end);
  }
}

final class _RafByteSource implements _ByteSource {
  _RafByteSource(this._raf) : length = _raf.lengthSync();

  final RandomAccessFile _raf;

  @override
  final int length;

  @override
  Uint8List readAt(int offset, int count) {
    if (offset < 0 || offset >= length || count <= 0) {
      return Uint8List(0);
    }
    final safeCount = min(count, length - offset);
    _raf.setPositionSync(offset);
    return _raf.readSync(safeCount);
  }
}

final class _DirectoryEntry {
  const _DirectoryEntry({
    required this.name,
    required this.objectType,
    required this.startSector,
    required this.streamSize,
  });

  final String name;
  final int objectType;
  final int startSector;
  final int streamSize;
}

/// Pure-Dart MS-CFB (OLE2 Compound File Binary) reader for inspecting and
/// extracting streams from encrypted OOXML and legacy Office documents.
class Ole2CfbReader {
  Ole2CfbReader._(this._source) {
    _parse();
  }

  factory Ole2CfbReader.fromBytes(Uint8List bytes) {
    return Ole2CfbReader._(_MemoryByteSource(bytes));
  }

  factory Ole2CfbReader.fromRandomAccessFile(RandomAccessFile raf) {
    return Ole2CfbReader._(_RafByteSource(raf));
  }

  static const List<int> magicBytes = <int>[
    0xD0,
    0xCF,
    0x11,
    0xE0,
    0xA1,
    0xB1,
    0x1A,
    0xE1,
  ];

  static const int _maxRegSect = 0xFFFFFFFA;
  static const int _endOfChain = 0xFFFFFFFE;

  final _ByteSource _source;

  late final int _sectorSize;
  late final int _miniSectorSize;
  late final int _miniCutoff;
  late final int _firstMiniFatSector;
  late final int _numMiniFatSectors;
  late final List<int> _fat;

  _DirectoryEntry? _rootEntry;
  final Map<String, _DirectoryEntry> _streamsByLowerName =
      <String, _DirectoryEntry>{};

  List<int>? _miniFat;
  Uint8List? _miniStream;

  static bool isOle2Header(List<int> bytes) {
    if (bytes.length < magicBytes.length) return false;
    for (var i = 0; i < magicBytes.length; i++) {
      if (bytes[i] != magicBytes[i]) return false;
    }
    return true;
  }

  static String _normalizeName(String name) {
    var normalized = name.trim().toLowerCase();
    while (normalized.startsWith('/')) {
      normalized = normalized.substring(1);
    }
    return normalized;
  }

  bool hasStream(String name) =>
      _streamsByLowerName.containsKey(_normalizeName(name));

  Uint8List? readStream(String name) => _readStreamInternal(name, null);

  Uint8List? readStreamPrefix(String name, int maxBytes) =>
      _readStreamInternal(name, maxBytes);

  int _sectorOffset(int sectorId) => (sectorId + 1) * _sectorSize;

  void _parse() {
    final headerBytes = _source.readAt(0, 512);
    if (headerBytes.length < 512 || !isOle2Header(headerBytes)) {
      throw const FormatException('Invalid OLE2/CFB header.');
    }

    final header = ByteData.sublistView(headerBytes);
    final sectorShift = header.getUint16(0x1E, Endian.little);
    if (sectorShift != 9 && sectorShift != 12) {
      throw FormatException('Unsupported OLE2 sector shift: $sectorShift');
    }
    _sectorSize = 1 << sectorShift;

    final miniSectorShift = header.getUint16(0x20, Endian.little);
    if (miniSectorShift < 1 || miniSectorShift >= sectorShift) {
      throw FormatException(
        'Unsupported OLE2 mini-sector shift: $miniSectorShift',
      );
    }
    _miniSectorSize = 1 << miniSectorShift;

    final firstDirSector = header.getUint32(0x30, Endian.little);
    _miniCutoff = header.getUint32(0x38, Endian.little);
    _firstMiniFatSector = header.getUint32(0x3C, Endian.little);
    _numMiniFatSectors = header.getUint32(0x40, Endian.little);
    final firstDifatSector = header.getUint32(0x44, Endian.little);
    final numDifatSectors = header.getUint32(0x48, Endian.little);

    // 1. Collect FAT sector indices from header DIFAT (109 entries) + DIFAT chain.
    final fatSectorIds = <int>[];
    for (var i = 0; i < 109; i++) {
      final sect = header.getUint32(0x4C + (i * 4), Endian.little);
      if (sect <= _maxRegSect) {
        fatSectorIds.add(sect);
      }
    }

    var difatSector = firstDifatSector;
    final visitedDifat = <int>{};
    final intsPerSector = _sectorSize ~/ 4;
    for (var step = 0;
        step < numDifatSectors &&
            difatSector <= _maxRegSect &&
            visitedDifat.add(difatSector);
        step++) {
      final sectorBytes =
          _source.readAt(_sectorOffset(difatSector), _sectorSize);
      if (sectorBytes.length < _sectorSize) break;
      final sectorData = ByteData.sublistView(sectorBytes);
      for (var i = 0; i < intsPerSector - 1; i++) {
        final sect = sectorData.getUint32(i * 4, Endian.little);
        if (sect <= _maxRegSect) {
          fatSectorIds.add(sect);
        }
      }
      difatSector = sectorData.getUint32((intsPerSector - 1) * 4, Endian.little);
    }

    // 2. Build full FAT table.
    final fat = <int>[];
    for (final fatSectId in fatSectorIds) {
      final sectorBytes = _source.readAt(_sectorOffset(fatSectId), _sectorSize);
      if (sectorBytes.length < 4) continue;
      final sectorData = ByteData.sublistView(sectorBytes);
      final count = sectorBytes.length ~/ 4;
      for (var i = 0; i < count; i++) {
        fat.add(sectorData.getUint32(i * 4, Endian.little));
      }
    }
    _fat = fat;

    // 3. Read Directory entries along the directory FAT chain.
    final dirBytes = _readFatChain(firstDirSector, null);
    for (var off = 0; off + 128 <= dirBytes.length; off += 128) {
      final entryView = Uint8List.sublistView(dirBytes, off, off + 128);
      final entryData = ByteData.sublistView(entryView);
      final objectType = entryData.getUint8(0x42);
      if (objectType != 1 && objectType != 2 && objectType != 5) {
        continue;
      }

      final nameByteLen = entryData.getUint16(0x40, Endian.little).clamp(0, 64);
      final codeUnits = <int>[];
      for (var i = 0; i + 1 < nameByteLen; i += 2) {
        final unit = entryData.getUint16(i, Endian.little);
        if (unit == 0) break;
        codeUnits.add(unit);
      }
      final name = String.fromCharCodes(codeUnits);
      final startSector = entryData.getUint32(0x74, Endian.little);
      final lowSize = entryData.getUint32(0x78, Endian.little);
      final highSize = entryData.getUint32(0x7C, Endian.little);
      final streamSize =
          sectorShift == 9 ? lowSize : (lowSize | (highSize << 32));

      final entry = _DirectoryEntry(
        name: name,
        objectType: objectType,
        startSector: startSector,
        streamSize: streamSize,
      );

      if (objectType == 5) {
        _rootEntry = entry;
      } else if (objectType == 2 && name.isNotEmpty) {
        _streamsByLowerName.putIfAbsent(_normalizeName(name), () => entry);
      }
    }
  }

  Uint8List _readFatChain(int startSector, int? byteLimit) {
    if (startSector > _maxRegSect || startSector >= _fat.length) {
      return Uint8List(0);
    }

    final builder = BytesBuilder(copy: false);
    final visited = <int>{};
    var sector = startSector;
    var remaining = byteLimit ?? (_fat.length * _sectorSize);

    while (sector <= _maxRegSect &&
        sector < _fat.length &&
        remaining > 0 &&
        visited.add(sector)) {
      final toRead = min(_sectorSize, remaining);
      final chunk = _source.readAt(_sectorOffset(sector), toRead);
      if (chunk.isEmpty) break;
      builder.add(chunk);
      remaining -= chunk.length;
      final next = _fat[sector];
      if (next == _endOfChain || next > _maxRegSect) break;
      sector = next;
    }
    return builder.takeBytes();
  }

  void _ensureMiniStreamLoaded() {
    if (_miniFat != null && _miniStream != null) return;

    final miniFatBytes = _numMiniFatSectors == 0
        ? Uint8List(0)
        : _readFatChain(
            _firstMiniFatSector,
            _numMiniFatSectors * _sectorSize,
          );
    final miniFat = <int>[];
    final data = ByteData.sublistView(miniFatBytes);
    for (var i = 0; i + 4 <= miniFatBytes.length; i += 4) {
      miniFat.add(data.getUint32(i, Endian.little));
    }
    _miniFat = miniFat;

    final root = _rootEntry;
    if (root == null || root.startSector > _maxRegSect || root.streamSize <= 0) {
      _miniStream = Uint8List(0);
    } else {
      _miniStream = _readFatChain(root.startSector, root.streamSize);
    }
  }

  Uint8List? _readStreamInternal(String name, int? maxBytes) {
    final entry = _streamsByLowerName[_normalizeName(name)];
    if (entry == null) return null;
    if (entry.streamSize <= 0) return Uint8List(0);

    final targetLen =
        maxBytes == null ? entry.streamSize : min(entry.streamSize, maxBytes);
    if (targetLen <= 0) return Uint8List(0);

    if (entry.streamSize < _miniCutoff) {
      _ensureMiniStreamLoaded();
      final miniStream = _miniStream!;
      final miniFat = _miniFat!;
      if (miniStream.isEmpty || miniFat.isEmpty) {
        return Uint8List(0);
      }

      final builder = BytesBuilder(copy: false);
      final visited = <int>{};
      var sector = entry.startSector;
      var remaining = targetLen;

      while (sector <= _maxRegSect &&
          sector < miniFat.length &&
          remaining > 0 &&
          visited.add(sector)) {
        final off = sector * _miniSectorSize;
        if (off >= miniStream.length) break;
        final chunkLen = min(_miniSectorSize, min(remaining, miniStream.length - off));
        builder.add(Uint8List.sublistView(miniStream, off, off + chunkLen));
        remaining -= chunkLen;
        final next = miniFat[sector];
        if (next == _endOfChain || next > _maxRegSect) break;
        sector = next;
      }
      return builder.takeBytes();
    }

    return _readFatChain(entry.startSector, targetLen);
  }
}
