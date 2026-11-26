import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:pointycastle/export.dart' as pc;
import 'package:xml/xml.dart';

import '../constants/app_strings.dart';
import '../constants/supported_formats.dart';
import '../errors/document_failure.dart';
import '../utils/isolate_runner.dart';
import '../utils/ole2_cfb_reader.dart';

enum DocumentProtectionType {
  none,
  officeEncryptedContainer,
  zipEncrypted,
  legacyOfficeEncrypted,
}

class DocumentProtectionInfo {
  const DocumentProtectionInfo({
    this.type = DocumentProtectionType.none,
  });

  const DocumentProtectionInfo.unprotected()
      : type = DocumentProtectionType.none;

  final DocumentProtectionType type;

  bool get isProtected => type != DocumentProtectionType.none;
}

sealed class DocumentUnlockResult {
  const DocumentUnlockResult();
}

final class DocumentUnlockSuccess extends DocumentUnlockResult {
  const DocumentUnlockSuccess({
    this.decryptedBytes,
    this.verifiedInApp = true,
  });

  final Uint8List? decryptedBytes;
  final bool verifiedInApp;
}

final class DocumentUnlockWrongPassword extends DocumentUnlockResult {
  const DocumentUnlockWrongPassword();
}

final class DocumentUnlockUnsupportedCipher extends DocumentUnlockResult {
  const DocumentUnlockUnsupportedCipher(this.message);

  final String message;
}

abstract class _InspectSource {
  int get length;
  Uint8List readAt(int offset, int count);
  Ole2CfbReader openOle2();
}

final class _MemoryInspectSource implements _InspectSource {
  _MemoryInspectSource(this._bytes);

  final Uint8List _bytes;

  @override
  int get length => _bytes.length;

  @override
  Uint8List readAt(int offset, int count) {
    if (offset < 0 || offset >= _bytes.length || count <= 0) {
      return Uint8List(0);
    }
    return Uint8List.sublistView(_bytes, offset, min(offset + count, _bytes.length));
  }

  @override
  Ole2CfbReader openOle2() => Ole2CfbReader.fromBytes(_bytes);
}

final class _FileInspectSource implements _InspectSource {
  _FileInspectSource(this._raf) : length = _raf.lengthSync();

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

  @override
  Ole2CfbReader openOle2() => Ole2CfbReader.fromRandomAccessFile(_raf);
}

/// Detects password protection across Office (OOXML Agile/Standard, legacy
/// .doc/.xls/.ppt), encrypted ZIP archives, and decrypts supported protected
/// documents in memory on a background isolate.
class DocumentProtectionService {
  const DocumentProtectionService();

  static const _passwordKeyEncryptorUri =
      'http://schemas.microsoft.com/office/2006/keyEncryptor/password';

  DocumentProtectionInfo inspectFileSync(
    String filePath,
    DocumentFormat format,
  ) {
    final file = File(filePath);
    if (!file.existsSync()) {
      return const DocumentProtectionInfo.unprotected();
    }
    RandomAccessFile? raf;
    try {
      raf = file.openSync(mode: FileMode.read);
      return _inspectSource(_FileInspectSource(raf), format);
    } catch (_) {
      return const DocumentProtectionInfo.unprotected();
    } finally {
      raf?.closeSync();
    }
  }

  DocumentProtectionInfo inspectBytesSync(
    Uint8List bytes,
    DocumentFormat format,
  ) {
    try {
      return _inspectSource(_MemoryInspectSource(bytes), format);
    } catch (_) {
      return const DocumentProtectionInfo.unprotected();
    }
  }

  Future<DocumentUnlockResult> unlockFile({
    required String filePath,
    required DocumentFormat format,
    required String password,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileNotFoundFailure(filePath);
    }
    final bytes = await file.readAsBytes();
    return unlockBytes(bytes: bytes, format: format, password: password);
  }

  Future<DocumentUnlockResult> unlockBytes({
    required Uint8List bytes,
    required DocumentFormat format,
    required String password,
  }) {
    return runInBackground(
      () => unlockBytesSync(
        bytes: bytes,
        format: format,
        password: password,
      ),
    );
  }

  static DocumentProtectionInfo _inspectSource(
    _InspectSource source,
    DocumentFormat format,
  ) {
    if (source.length < 8) {
      return const DocumentProtectionInfo.unprotected();
    }

    final head = source.readAt(0, 30);
    if (Ole2CfbReader.isOle2Header(head)) {
      final cfb = source.openOle2();

      if (cfb.hasStream('EncryptionInfo') && cfb.hasStream('EncryptedPackage')) {
        return const DocumentProtectionInfo(
          type: DocumentProtectionType.officeEncryptedContainer,
        );
      }

      if (format == DocumentFormat.doc || cfb.hasStream('WordDocument')) {
        final wordDoc = cfb.readStreamPrefix('WordDocument', 16);
        if (wordDoc != null && wordDoc.length >= 12 && (wordDoc[11] & 0x01) != 0) {
          return const DocumentProtectionInfo(
            type: DocumentProtectionType.legacyOfficeEncrypted,
          );
        }
      }

      if (format == DocumentFormat.xls ||
          cfb.hasStream('Workbook') ||
          cfb.hasStream('Book')) {
        final wb = cfb.readStreamPrefix('Workbook', 4096) ??
            cfb.readStreamPrefix('Book', 4096);
        if (wb != null && _biffHasFilePass(wb)) {
          return const DocumentProtectionInfo(
            type: DocumentProtectionType.legacyOfficeEncrypted,
          );
        }
      }

      if (format == DocumentFormat.ppt ||
          cfb.hasStream('PowerPoint Document')) {
        if (cfb.hasStream('EncryptedSummary')) {
          return const DocumentProtectionInfo(
            type: DocumentProtectionType.legacyOfficeEncrypted,
          );
        }
      }
      return const DocumentProtectionInfo.unprotected();
    }

    if (_isZipHeader(head)) {
      if (_isZipEncrypted(source, head)) {
        return const DocumentProtectionInfo(
          type: DocumentProtectionType.zipEncrypted,
        );
      }
    }

    return const DocumentProtectionInfo.unprotected();
  }

  static bool _isZipHeader(Uint8List head) {
    if (head.length < 4) return false;
    return head[0] == 0x50 &&
        head[1] == 0x4B &&
        ((head[2] == 0x03 && head[3] == 0x04) ||
            (head[2] == 0x05 && head[3] == 0x06) ||
            (head[2] == 0x07 && head[3] == 0x08));
  }

  static bool _isZipEncrypted(_InspectSource source, Uint8List head) {
    // Check ZIP End of Central Directory & Central Directory entries cleanly.
    final tailLen = min(source.length, 65557);
    final tailOffset = source.length - tailLen;
    final tail = source.readAt(tailOffset, tailLen);
    for (var i = tail.length - 22; i >= 0; i--) {
      if (tail[i] == 0x50 &&
          tail[i + 1] == 0x4B &&
          tail[i + 2] == 0x05 &&
          tail[i + 3] == 0x06) {
        final commentLen =
            ByteData.sublistView(tail, i + 20, i + 22).getUint16(0, Endian.little);
        if (i + 22 + commentLen <= tail.length) {
          final eocd = ByteData.sublistView(tail, i, i + 22);
          final cdSize = eocd.getUint32(12, Endian.little);
          final cdOffset = eocd.getUint32(16, Endian.little);
          if (cdOffset + cdSize <= source.length && cdSize <= 8 * 1024 * 1024) {
            final cd = source.readAt(cdOffset, cdSize);
            var pos = 0;
            while (pos + 46 <= cd.length) {
              if (cd[pos] != 0x50 ||
                  cd[pos + 1] != 0x4B ||
                  cd[pos + 2] != 0x01 ||
                  cd[pos + 3] != 0x02) {
                break;
              }
              final header = ByteData.sublistView(cd, pos, pos + 46);
              final gpFlags = header.getUint16(8, Endian.little);
              final nameLen = header.getUint16(28, Endian.little);
              final extraLen = header.getUint16(30, Endian.little);
              final commentEntryLen = header.getUint16(32, Endian.little);
              if ((gpFlags & 0x0001) != 0) {
                return true;
              }
              pos += 46 + nameLen + extraLen + commentEntryLen;
            }
            return false;
          }
        }
      }
    }

    // Fallback: inspect first local file header general-purpose bit flag (bit 0).
    if (head.length >= 8 &&
        head[0] == 0x50 &&
        head[1] == 0x4B &&
        head[2] == 0x03 &&
        head[3] == 0x04) {
      final flag = ByteData.sublistView(head, 6, 8).getUint16(0, Endian.little);
      return (flag & 0x0001) != 0;
    }
    return false;
  }

  static bool _biffHasFilePass(Uint8List stream) {
    var pos = 0;
    var records = 0;
    while (pos + 4 <= stream.length && records < 64) {
      final data = ByteData.sublistView(stream, pos, pos + 4);
      final recordId = data.getUint16(0, Endian.little);
      final recordLen = data.getUint16(2, Endian.little);
      if (recordId == 0x002F) {
        return true;
      }
      if (recordId == 0x000A && records > 0) {
        return false;
      }
      pos += 4 + recordLen;
      records++;
    }
    return false;
  }

  static DocumentUnlockResult unlockBytesSync({
    required Uint8List bytes,
    required DocumentFormat format,
    required String password,
  }) {
    final protection = _inspectSource(_MemoryInspectSource(bytes), format);
    switch (protection.type) {
      case DocumentProtectionType.none:
        return DocumentUnlockSuccess(decryptedBytes: bytes);
      case DocumentProtectionType.officeEncryptedContainer:
        return _unlockOfficeContainer(bytes, password);
      case DocumentProtectionType.zipEncrypted:
        return _unlockEncryptedZip(bytes, password);
      case DocumentProtectionType.legacyOfficeEncrypted:
        return _verifyLegacyOffice(bytes, format, password);
    }
  }

  static DocumentUnlockResult _unlockEncryptedZip(
    Uint8List bytes,
    String password,
  ) {
    try {
      final decoded = ZipDecoder().decodeBytes(
        bytes,
        verify: true,
        password: password,
      );
      final plainArchive = Archive();
      for (final file in decoded) {
        if (file.isDirectory) {
          plainArchive.add(ArchiveFile.directory(file.name));
        } else {
          final content = file.readBytes();
          if (content == null) {
            return const DocumentUnlockWrongPassword();
          }
          plainArchive.add(ArchiveFile.bytes(file.name, content));
        }
      }
      final encoded = ZipEncoder().encode(plainArchive);
      return DocumentUnlockSuccess(decryptedBytes: Uint8List.fromList(encoded));
    } on ArchivePasswordException {
      return const DocumentUnlockWrongPassword();
    } on ArchiveMacException {
      return const DocumentUnlockWrongPassword();
    } on ArchiveException {
      return const DocumentUnlockWrongPassword();
    }
  }

  static DocumentUnlockResult _unlockOfficeContainer(
    Uint8List bytes,
    String password,
  ) {
    try {
      final cfb = Ole2CfbReader.fromBytes(bytes);
      final encryptionInfo = cfb.readStream('EncryptionInfo');
      final encryptedPackage = cfb.readStream('EncryptedPackage');
      if (encryptionInfo == null ||
          encryptionInfo.length < 8 ||
          encryptedPackage == null ||
          encryptedPackage.length < 8) {
        return const DocumentUnlockUnsupportedCipher(
          AppStrings.legacyEncryptedUnsupportedCipher,
        );
      }

      final versionView = ByteData.sublistView(encryptionInfo, 0, 8);
      final versionMajor = versionView.getUint16(0, Endian.little);
      final versionMinor = versionView.getUint16(2, Endian.little);

      if (versionMajor == 4 && versionMinor == 4) {
        return _decryptAgileEncryption(
          encryptionInfo,
          encryptedPackage,
          password,
        );
      }
      if (versionMajor >= 2 && versionMajor <= 4 && versionMinor == 2) {
        return _decryptStandardEncryption(
          encryptionInfo,
          encryptedPackage,
          password,
        );
      }

      return const DocumentUnlockUnsupportedCipher(
        AppStrings.legacyEncryptedUnsupportedCipher,
      );
    } catch (e) {
      throw DocumentPasswordFailure('Failed to decrypt document', e);
    }
  }

  static DocumentUnlockResult _decryptAgileEncryption(
    Uint8List encryptionInfo,
    Uint8List encryptedPackage,
    String password,
  ) {
    var xmlRaw = utf8.decode(
      Uint8List.sublistView(encryptionInfo, 8),
      allowMalformed: true,
    );
    final nulIndex = xmlRaw.indexOf('\u0000');
    if (nulIndex >= 0) {
      xmlRaw = xmlRaw.substring(0, nulIndex);
    }
    final xmlDoc = XmlDocument.parse(xmlRaw.trim());

    final keyDataEl = xmlDoc.findAllElements('keyData').firstOrNull;
    if (keyDataEl == null) {
      throw const DocumentPasswordFailure('Missing Agile keyData metadata.');
    }

    XmlElement? passwordEncryptor;
    for (final encryptor in xmlDoc.findAllElements('keyEncryptor')) {
      if (encryptor.getAttribute('uri') == _passwordKeyEncryptorUri) {
        passwordEncryptor = encryptor.childElements.firstWhere(
          (el) => el.name.local == 'encryptedKey',
          orElse: () => encryptor.childElements.first,
        );
        break;
      }
    }
    if (passwordEncryptor == null) {
      return const DocumentUnlockUnsupportedCipher(
        AppStrings.legacyEncryptedUnsupportedCipher,
      );
    }

    final spinCount =
        int.parse(passwordEncryptor.getAttribute('spinCount') ?? '100000');
    final encKeySalt = base64.decode(
      passwordEncryptor.getAttribute('saltValue') ?? '',
    );
    final encKeyBlockSize =
        int.parse(passwordEncryptor.getAttribute('blockSize') ?? '16');
    final encKeyBits =
        int.parse(passwordEncryptor.getAttribute('keyBits') ?? '256');
    final encKeyHashSize =
        int.parse(passwordEncryptor.getAttribute('hashSize') ?? '64');
    final encKeyHashAlg =
        passwordEncryptor.getAttribute('hashAlgorithm') ?? 'SHA512';
    final encKeyChaining =
        passwordEncryptor.getAttribute('cipherChaining') ?? 'ChainingModeCBC';

    final encVerifierInput = base64.decode(
      passwordEncryptor.getAttribute('encryptedVerifierHashInput') ?? '',
    );
    final encVerifierHash = base64.decode(
      passwordEncryptor.getAttribute('encryptedVerifierHashValue') ?? '',
    );
    final encKeyValue = base64.decode(
      passwordEncryptor.getAttribute('encryptedKeyValue') ?? '',
    );

    final baseHash = _spinHashPassword(
      password: password,
      salt: encKeySalt,
      spinCount: spinCount,
      hashAlgorithm: encKeyHashAlg,
    );

    final verifierIv = _fitLength(
      encKeySalt,
      encKeyBlockSize,
      padByte: 0x36,
    );
    final verifierInputKey = _agileDeriveKey(
      baseHash: baseHash,
      blockKey: const <int>[0xfe, 0xa7, 0xd2, 0x76, 0x3b, 0x4b, 0x9e, 0x79],
      keyBits: encKeyBits,
      hashAlgorithm: encKeyHashAlg,
    );
    final verifierHashKey = _agileDeriveKey(
      baseHash: baseHash,
      blockKey: const <int>[0xd7, 0xaa, 0x0f, 0x6d, 0x30, 0x61, 0x34, 0x4e],
      keyBits: encKeyBits,
      hashAlgorithm: encKeyHashAlg,
    );

    final decryptedVerifierInput = _decryptAesBlockCipher(
      key: verifierInputKey,
      iv: verifierIv,
      input: Uint8List.fromList(encVerifierInput),
      chaining: encKeyChaining,
    );
    final decryptedVerifierHash = _decryptAesBlockCipher(
      key: verifierHashKey,
      iv: verifierIv,
      input: Uint8List.fromList(encVerifierHash),
      chaining: encKeyChaining,
    );

    final saltLen = min(encKeySalt.length, decryptedVerifierInput.length);
    final actualHash = _hashBytes(
      encKeyHashAlg,
      Uint8List.sublistView(decryptedVerifierInput, 0, saltLen),
    );
    final expectedHashPrefix = Uint8List.sublistView(
      decryptedVerifierHash,
      0,
      min(encKeyHashSize, decryptedVerifierHash.length),
    );

    // ignore: avoid_print
    print('[AGILE DEBUG] encKeySalt first8: ${encKeySalt.take(8).map((e) => e.toRadixString(16).padLeft(2,'0')).join(' ')}');
    // ignore: avoid_print
    print('[AGILE DEBUG] baseHash first8: ${baseHash.take(8).map((e) => e.toRadixString(16).padLeft(2,'0')).join(' ')}');
    // ignore: avoid_print
    print('[AGILE DEBUG] verifierIv first8: ${verifierIv.take(8).map((e) => e.toRadixString(16).padLeft(2,'0')).join(' ')}');
    // ignore: avoid_print
    print('[AGILE DEBUG] verifierInputKey first8: ${verifierInputKey.take(8).map((e) => e.toRadixString(16).padLeft(2,'0')).join(' ')}');
    // ignore: avoid_print
    print('[AGILE DEBUG] decryptedVerifierInput first8: ${decryptedVerifierInput.take(8).map((e) => e.toRadixString(16).padLeft(2,'0')).join(' ')}');
    // ignore: avoid_print
    print('[AGILE DEBUG] actualHash first8: ${actualHash.take(8).map((e) => e.toRadixString(16).padLeft(2,'0')).join(' ')}');
    // ignore: avoid_print
    print('[AGILE DEBUG] expectedHash first8: ${expectedHashPrefix.take(8).map((e) => e.toRadixString(16).padLeft(2,'0')).join(' ')}');

    if (!_bytesEqual(
      Uint8List.sublistView(actualHash, 0, min(actualHash.length, encKeyHashSize)),
      expectedHashPrefix,
    )) {
      return const DocumentUnlockWrongPassword();
    }

    final keyValueKey = _agileDeriveKey(
      baseHash: baseHash,
      blockKey: const <int>[0x14, 0x6e, 0x0b, 0xe7, 0xab, 0xac, 0xd0, 0xd6],
      keyBits: encKeyBits,
      hashAlgorithm: encKeyHashAlg,
    );
    final decryptedKeyValue = _decryptAesBlockCipher(
      key: keyValueKey,
      iv: verifierIv,
      input: Uint8List.fromList(encKeyValue),
      chaining: encKeyChaining,
    );

    final pkgKeyBits = int.parse(keyDataEl.getAttribute('keyBits') ?? '256');
    final pkgBlockSize =
        int.parse(keyDataEl.getAttribute('blockSize') ?? '16');
    final pkgHashAlg = keyDataEl.getAttribute('hashAlgorithm') ?? 'SHA512';
    final pkgChaining =
        keyDataEl.getAttribute('cipherChaining') ?? 'ChainingModeCBC';
    final pkgSalt = base64.decode(keyDataEl.getAttribute('saltValue') ?? '');

    final secretKey = _fitLength(decryptedKeyValue, pkgKeyBits ~/ 8, padByte: 0);

    final totalSize =
        ByteData.sublistView(encryptedPackage, 0, 8).getUint64(0, Endian.little);
    final encryptedPayloadLen = encryptedPackage.length - 8;
    if (totalSize > encryptedPayloadLen) {
      throw const DocumentPasswordFailure(
        'EncryptedPackage length mismatch.',
      );
    }

    final out = Uint8List(totalSize);
    final segInput = Uint8List(pkgSalt.length + 4)..setAll(0, pkgSalt);
    final segData = ByteData.sublistView(segInput);
    var outOffset = 0;

    for (var segIndex = 0, srcOffset = 8;
        srcOffset < encryptedPackage.length && outOffset < totalSize;
        segIndex++, srcOffset += 4096) {
      segData.setUint32(pkgSalt.length, segIndex, Endian.little);
      final segIvHash = _hashBytes(pkgHashAlg, segInput);
      final segIv = _fitLength(segIvHash, pkgBlockSize, padByte: 0x36);

      final end = min(srcOffset + 4096, encryptedPackage.length);
      final segment = Uint8List.sublistView(encryptedPackage, srcOffset, end);
      final decryptedSegment = _decryptAesBlockCipher(
        key: secretKey,
        iv: segIv,
        input: segment,
        chaining: pkgChaining,
      );

      final copyLen = min(decryptedSegment.length, totalSize - outOffset);
      out.setRange(outOffset, outOffset + copyLen, decryptedSegment);
      outOffset += copyLen;
    }

    return DocumentUnlockSuccess(decryptedBytes: out);
  }

  static DocumentUnlockResult _decryptStandardEncryption(
    Uint8List encryptionInfo,
    Uint8List encryptedPackage,
    String password,
  ) {
    final headerSize =
        ByteData.sublistView(encryptionInfo, 8, 12).getUint32(0, Endian.little);
    if (12 + headerSize + 24 > encryptionInfo.length) {
      throw const DocumentPasswordFailure('Truncated Standard EncryptionInfo.');
    }

    final encHeader = ByteData.sublistView(encryptionInfo, 12, 12 + headerSize);
    final algId = encHeader.getUint32(8, Endian.little);
    final keySizeBits = encHeader.getUint32(16, Endian.little);

    final vOff = 12 + headerSize;
    final saltSize =
        ByteData.sublistView(encryptionInfo, vOff, vOff + 4).getUint32(0, Endian.little);
    if (vOff + 4 + saltSize + 16 + 4 > encryptionInfo.length) {
      throw const DocumentPasswordFailure('Truncated Standard Verifier.');
    }
    final salt = Uint8List.sublistView(
      encryptionInfo,
      vOff + 4,
      vOff + 4 + saltSize,
    );
    final verifierOff = vOff + 4 + saltSize;
    final encVerifier = Uint8List.sublistView(
      encryptionInfo,
      verifierOff,
      verifierOff + 16,
    );
    final verifierHashSize = ByteData.sublistView(
      encryptionInfo,
      verifierOff + 16,
      verifierOff + 20,
    ).getUint32(0, Endian.little);
    final encVerifierHash = Uint8List.sublistView(
      encryptionInfo,
      verifierOff + 20,
    );

    final baseHash = _spinHashPassword(
      password: password,
      salt: salt,
      spinCount: 50000,
      hashAlgorithm: 'SHA1',
    );

    if (algId == 0x6801) {
      // RC4 CryptoAPI inside Standard Encryption
      final keyLenBytes = keySizeBits == 0 ? 5 : keySizeBits ~/ 8;
      final rc4Key = _deriveStandardCryptoApiRc4Key(
        baseHash: baseHash,
        blockIndex: 0,
        keyLenBytes: keyLenBytes,
      );
      final rc4 = pc.RC4Engine()..init(false, pc.KeyParameter(rc4Key));
      final verifier = Uint8List(16);
      rc4.processBytes(encVerifier, 0, 16, verifier, 0);
      final decHashLen = min(20, encVerifierHash.length);
      final verifierHash = Uint8List(decHashLen);
      rc4.processBytes(encVerifierHash, 0, decHashLen, verifierHash, 0);

      final actualHash = _hashBytes('SHA1', verifier);
      if (!_bytesEqual(
        Uint8List.sublistView(actualHash, 0, min(verifierHashSize, 20)),
        Uint8List.sublistView(verifierHash, 0, min(verifierHashSize, decHashLen)),
      )) {
        return const DocumentUnlockWrongPassword();
      }

      final totalSize = ByteData.sublistView(encryptedPackage, 0, 8)
          .getUint64(0, Endian.little);
      final out = Uint8List(totalSize);
      var outOffset = 0;
      for (var block = 0, srcOffset = 8;
          srcOffset < encryptedPackage.length && outOffset < totalSize;
          block++, srcOffset += 512) {
        final chunkLen = min(512, encryptedPackage.length - srcOffset);
        final blockKey = _deriveStandardCryptoApiRc4Key(
          baseHash: baseHash,
          blockIndex: block,
          keyLenBytes: keyLenBytes,
        );
        final blockRc4 = pc.RC4Engine()..init(false, pc.KeyParameter(blockKey));
        final decChunk = Uint8List(chunkLen);
        blockRc4.processBytes(encryptedPackage, srcOffset, chunkLen, decChunk, 0);
        final copyLen = min(chunkLen, totalSize - outOffset);
        out.setRange(outOffset, outOffset + copyLen, decChunk);
        outOffset += copyLen;
      }
      return DocumentUnlockSuccess(decryptedBytes: out);
    }

    // Standard AES (128 / 192 / 256 ECB)
    final keyLenBytes = keySizeBits == 0 ? 16 : keySizeBits ~/ 8;
    final key = _deriveStandardAesKey(baseHash: baseHash, keyLenBytes: keyLenBytes);

    final verifier = _decryptAesBlockCipher(
      key: key,
      iv: null,
      input: Uint8List.fromList(encVerifier),
      chaining: 'ChainingModeECB',
    );
    final decVerifierHash = _decryptAesBlockCipher(
      key: key,
      iv: null,
      input: Uint8List.fromList(
        encVerifierHash.length >= 32
            ? Uint8List.sublistView(encVerifierHash, 0, 32)
            : encVerifierHash,
      ),
      chaining: 'ChainingModeECB',
    );

    final actualHash = _hashBytes('SHA1', verifier);
    final checkLen = min(verifierHashSize, min(actualHash.length, decVerifierHash.length));
    if (!_bytesEqual(
      Uint8List.sublistView(actualHash, 0, checkLen),
      Uint8List.sublistView(decVerifierHash, 0, checkLen),
    )) {
      return const DocumentUnlockWrongPassword();
    }

    final totalSize =
        ByteData.sublistView(encryptedPackage, 0, 8).getUint64(0, Endian.little);
    final payload = Uint8List.sublistView(encryptedPackage, 8);
    if (totalSize > payload.length) {
      throw const DocumentPasswordFailure('EncryptedPackage length mismatch.');
    }

    final decrypted = _decryptAesBlockCipher(
      key: key,
      iv: null,
      input: Uint8List.fromList(payload),
      chaining: 'ChainingModeECB',
    );
    return DocumentUnlockSuccess(
      decryptedBytes: Uint8List.fromList(Uint8List.sublistView(decrypted, 0, totalSize)),
    );
  }

  static DocumentUnlockResult _verifyLegacyOffice(
    Uint8List bytes,
    DocumentFormat format,
    String password,
  ) {
    final cfb = Ole2CfbReader.fromBytes(bytes);

    if (format == DocumentFormat.doc || cfb.hasStream('WordDocument')) {
      final wordDoc = cfb.readStreamPrefix('WordDocument', 16);
      if (wordDoc != null && wordDoc.length >= 12) {
        final useTable1 = (wordDoc[11] & 0x02) != 0;
        final tableBytes =
            cfb.readStreamPrefix(useTable1 ? '1Table' : '0Table', 1024);
        if (tableBytes != null && tableBytes.length >= 52) {
          final ver = ByteData.sublistView(tableBytes, 0, 4).getUint32(0, Endian.little);
          if (ver == 0x00010001) {
            return _verifyStandardRc4Verifier(
              salt: Uint8List.sublistView(tableBytes, 4, 20),
              encVerifier: Uint8List.sublistView(tableBytes, 20, 36),
              encVerifierHash: Uint8List.sublistView(tableBytes, 36, 52),
              password: password,
            );
          }
          final vMajor = ver & 0xFFFF;
          final vMinor = (ver >> 16) & 0xFFFF;
          if (vMajor >= 2 && vMajor <= 4 && vMinor == 2) {
            return _verifyCryptoApiRc4Verifier(tableBytes, password);
          }
        }
      }
    }

    if (format == DocumentFormat.xls ||
        cfb.hasStream('Workbook') ||
        cfb.hasStream('Book')) {
      final wb = cfb.readStreamPrefix('Workbook', 4096) ??
          cfb.readStreamPrefix('Book', 4096);
      if (wb != null) {
        var pos = 0;
        while (pos + 4 <= wb.length) {
          final d = ByteData.sublistView(wb, pos, pos + 4);
          final recId = d.getUint16(0, Endian.little);
          final recLen = d.getUint16(2, Endian.little);
          if (recId == 0x002F && pos + 4 + recLen <= wb.length) {
            final body = Uint8List.sublistView(wb, pos + 4, pos + 4 + recLen);
            if (body.length >= 2) {
              final encType =
                  ByteData.sublistView(body, 0, 2).getUint16(0, Endian.little);
              if (encType == 0x0001 && body.length >= 54) {
                final ver =
                    ByteData.sublistView(body, 2, 6).getUint32(0, Endian.little);
                if (ver == 0x00010001) {
                  return _verifyStandardRc4Verifier(
                    salt: Uint8List.sublistView(body, 6, 22),
                    encVerifier: Uint8List.sublistView(body, 22, 38),
                    encVerifierHash: Uint8List.sublistView(body, 38, 54),
                    password: password,
                  );
                }
                final vMajor = ver & 0xFFFF;
                final vMinor = (ver >> 16) & 0xFFFF;
                if (vMajor >= 2 && vMajor <= 4 && vMinor == 2) {
                  return _verifyCryptoApiRc4Verifier(
                    Uint8List.sublistView(body, 2),
                    password,
                  );
                }
              }
            }
            break;
          }
          pos += 4 + recLen;
        }
      }
    }

    return const DocumentUnlockUnsupportedCipher(
      AppStrings.legacyEncryptedUnsupportedCipher,
    );
  }

  static DocumentUnlockResult _verifyStandardRc4Verifier({
    required Uint8List salt,
    required Uint8List encVerifier,
    required Uint8List encVerifierHash,
    required String password,
  }) {
    final pwUtf16 = _utf16Le(password);
    final truncatedPw =
        pwUtf16.length > 32 ? Uint8List.sublistView(pwUtf16, 0, 32) : pwUtf16;
    final md5Pw = _hashBytes('MD5', truncatedPw);
    final trunc = Uint8List.sublistView(md5Pw, 0, 5);

    final repeated = Uint8List(16 * (5 + salt.length));
    for (var i = 0; i < 16; i++) {
      final base = i * (5 + salt.length);
      repeated.setRange(base, base + 5, trunc);
      repeated.setRange(base + 5, base + 5 + salt.length, salt);
    }

    final h = _hashBytes('MD5', repeated);
    final hTrunc = Uint8List.sublistView(h, 0, 5);
    final keyInput = Uint8List(9)..setRange(0, 5, hTrunc);
    ByteData.sublistView(keyInput).setUint32(5, 0, Endian.little);
    final rc4Key = _hashBytes('MD5', keyInput);

    final rc4 = pc.RC4Engine()..init(false, pc.KeyParameter(rc4Key));
    final verifier = Uint8List(16);
    final verifierHash = Uint8List(16);
    rc4.processBytes(encVerifier, 0, 16, verifier, 0);
    rc4.processBytes(encVerifierHash, 0, 16, verifierHash, 0);

    final actualHash = _hashBytes('MD5', verifier);
    if (!_bytesEqual(actualHash, verifierHash)) {
      return const DocumentUnlockWrongPassword();
    }
    return const DocumentUnlockSuccess(decryptedBytes: null, verifiedInApp: true);
  }

  static DocumentUnlockResult _verifyCryptoApiRc4Verifier(
    Uint8List infoAfterVersion,
    String password,
  ) {
    if (infoAfterVersion.length < 12) {
      return const DocumentUnlockUnsupportedCipher(
        AppStrings.legacyEncryptedUnsupportedCipher,
      );
    }
    final headerSize = ByteData.sublistView(infoAfterVersion, 8, 12)
        .getUint32(0, Endian.little);
    final vOff = 12 + headerSize;
    if (infoAfterVersion.length < vOff + 24) {
      return const DocumentUnlockUnsupportedCipher(
        AppStrings.legacyEncryptedUnsupportedCipher,
      );
    }
    final keySizeBits = ByteData.sublistView(infoAfterVersion, 28, 32)
        .getUint32(0, Endian.little);
    final saltSize = ByteData.sublistView(infoAfterVersion, vOff, vOff + 4)
        .getUint32(0, Endian.little);
    if (infoAfterVersion.length < vOff + 4 + saltSize + 40) {
      return const DocumentUnlockUnsupportedCipher(
        AppStrings.legacyEncryptedUnsupportedCipher,
      );
    }
    final salt = Uint8List.sublistView(
      infoAfterVersion,
      vOff + 4,
      vOff + 4 + saltSize,
    );
    final encVerifier = Uint8List.sublistView(
      infoAfterVersion,
      vOff + 4 + saltSize,
      vOff + 20 + saltSize,
    );
    final verifierHashSize = ByteData.sublistView(
      infoAfterVersion,
      vOff + 20 + saltSize,
      vOff + 24 + saltSize,
    ).getUint32(0, Endian.little);
    final encVerifierHash = Uint8List.sublistView(
      infoAfterVersion,
      vOff + 24 + saltSize,
    );

    final pwHash = _hashBytes(
      'SHA1',
      Uint8List.fromList([...salt, ..._utf16Le(password)]),
    );
    final keyLenBytes = keySizeBits == 0 ? 5 : keySizeBits ~/ 8;
    final rc4Key = _deriveStandardCryptoApiRc4Key(
      baseHash: pwHash,
      blockIndex: 0,
      keyLenBytes: keyLenBytes,
    );
    final rc4 = pc.RC4Engine()..init(false, pc.KeyParameter(rc4Key));
    final verifier = Uint8List(16);
    final hashOutLen = min(20, encVerifierHash.length);
    final verifierHash = Uint8List(hashOutLen);
    rc4.processBytes(encVerifier, 0, 16, verifier, 0);
    rc4.processBytes(encVerifierHash, 0, hashOutLen, verifierHash, 0);

    final actualHash = _hashBytes('SHA1', verifier);
    final checkLen = min(verifierHashSize, min(20, hashOutLen));
    if (!_bytesEqual(
      Uint8List.sublistView(actualHash, 0, checkLen),
      Uint8List.sublistView(verifierHash, 0, checkLen),
    )) {
      return const DocumentUnlockWrongPassword();
    }
    return const DocumentUnlockSuccess(decryptedBytes: null, verifiedInApp: true);
  }

  static Uint8List _spinHashPassword({
    required String password,
    required List<int> salt,
    required int spinCount,
    required String hashAlgorithm,
  }) {
    final pwBytes = _utf16Le(password);
    final initial = Uint8List(salt.length + pwBytes.length)
      ..setRange(0, salt.length, salt)
      ..setRange(salt.length, salt.length + pwBytes.length, pwBytes);

    var hash = _hashBytes(hashAlgorithm, initial);
    if (spinCount <= 0) return hash;

    final roundInput = Uint8List(4 + hash.length);
    final roundView = ByteData.sublistView(roundInput);
    for (var i = 0; i < spinCount; i++) {
      roundView.setUint32(0, i, Endian.little);
      roundInput.setRange(4, 4 + hash.length, hash);
      hash = _hashBytes(hashAlgorithm, roundInput);
    }
    return hash;
  }

  static Uint8List _agileDeriveKey({
    required Uint8List baseHash,
    required List<int> blockKey,
    required int keyBits,
    required String hashAlgorithm,
  }) {
    final input = Uint8List(baseHash.length + blockKey.length)
      ..setRange(0, baseHash.length, baseHash)
      ..setRange(baseHash.length, baseHash.length + blockKey.length, blockKey);
    final digest = _hashBytes(hashAlgorithm, input);
    return _fitLength(digest, keyBits ~/ 8, padByte: 0x36);
  }

  static Uint8List _deriveStandardAesKey({
    required Uint8List baseHash,
    required int keyLenBytes,
  }) {
    final hFinal = _hashBytes(
      'SHA1',
      Uint8List(baseHash.length + 4)..setRange(0, baseHash.length, baseHash),
    );
    final copyLen = min(20, hFinal.length);
    final buf1 = Uint8List(64)..fillRange(0, 64, 0x36);
    final buf2 = Uint8List(64)..fillRange(0, 64, 0x5C);
    for (var i = 0; i < copyLen; i++) {
      buf1[i] ^= hFinal[i];
      buf2[i] ^= hFinal[i];
    }
    final x1 = _hashBytes('SHA1', buf1);
    final x2 = _hashBytes('SHA1', buf2);
    final combined = Uint8List(x1.length + x2.length)
      ..setRange(0, x1.length, x1)
      ..setRange(x1.length, x1.length + x2.length, x2);
    return _fitLength(combined, keyLenBytes, padByte: 0);
  }

  static Uint8List _deriveStandardCryptoApiRc4Key({
    required Uint8List baseHash,
    required int blockIndex,
    required int keyLenBytes,
  }) {
    final input = Uint8List(baseHash.length + 4)
      ..setRange(0, baseHash.length, baseHash);
    ByteData.sublistView(input).setUint32(baseHash.length, blockIndex, Endian.little);
    final digest = _hashBytes('SHA1', input);
    if (keyLenBytes == 5) {
      return Uint8List(16)..setRange(0, 5, digest);
    }
    return _fitLength(digest, keyLenBytes, padByte: 0);
  }

  static Uint8List _decryptAesBlockCipher({
    required Uint8List key,
    required Uint8List? iv,
    required Uint8List input,
    required String chaining,
  }) {
    final aes = pc.AESEngine();
    final pc.BlockCipher cipher;
    final normChaining = chaining.toUpperCase();
    if (normChaining.contains('ECB')) {
      cipher = pc.ECBBlockCipher(aes)..init(false, pc.KeyParameter(key));
    } else if (normChaining.contains('CFB')) {
      cipher = pc.CFBBlockCipher(aes, 16)
        ..init(false, pc.ParametersWithIV(pc.KeyParameter(key), iv!));
    } else {
      cipher = pc.CBCBlockCipher(aes)
        ..init(false, pc.ParametersWithIV(pc.KeyParameter(key), iv!));
    }

    final blockSize = cipher.blockSize;
    final alignedLen = ((input.length + blockSize - 1) ~/ blockSize) * blockSize;
    final paddedIn = input.length == alignedLen
        ? input
        : (Uint8List(alignedLen)..setRange(0, input.length, input));
    final out = Uint8List(alignedLen);
    for (var offset = 0; offset < alignedLen; offset += blockSize) {
      cipher.processBlock(paddedIn, offset, out, offset);
    }
    return out.length == input.length
        ? out
        : Uint8List.fromList(Uint8List.sublistView(out, 0, input.length));
  }

  static Uint8List _hashBytes(String algorithm, List<int> input) {
    final norm = algorithm.toUpperCase().replaceAll('-', '');
    final List<int> bytes;
    switch (norm) {
      case 'MD5':
        bytes = crypto.md5.convert(input).bytes;
        break;
      case 'SHA256':
        bytes = crypto.sha256.convert(input).bytes;
        break;
      case 'SHA384':
        bytes = crypto.sha384.convert(input).bytes;
        break;
      case 'SHA512':
        bytes = crypto.sha512.convert(input).bytes;
        break;
      case 'SHA1':
      default:
        bytes = crypto.sha1.convert(input).bytes;
        break;
    }
    return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  }

  static Uint8List _utf16Le(String value) {
    final units = value.codeUnits;
    final bytes = Uint8List(units.length * 2);
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i < units.length; i++) {
      data.setUint16(i * 2, units[i], Endian.little);
    }
    return bytes;
  }

  static Uint8List _fitLength(
    Uint8List source,
    int length, {
    required int padByte,
  }) {
    if (source.length == length) return source;
    if (source.length > length) {
      return Uint8List.fromList(Uint8List.sublistView(source, 0, length));
    }
    return Uint8List(length)
      ..setRange(0, source.length, source)
      ..fillRange(source.length, length, padByte);
  }

  static bool _bytesEqual(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
