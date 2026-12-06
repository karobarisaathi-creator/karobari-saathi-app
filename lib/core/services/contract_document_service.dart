import 'dart:io';
import 'dart:typed_data';

import 'package:account_app/core/models/contract_model.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

class ContractDocumentService {
  static const int maxDocumentSizeBytes = 10 * 1024 * 1024;
  static const int maxDocumentsPerContract = 5;
  static const Uuid _uuid = Uuid();

  final FirebaseAuth _auth;
  final FirebaseStorage _storage;

  ContractDocumentService({
    FirebaseAuth? auth,
    FirebaseStorage? storage,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _storage = storage ?? FirebaseStorage.instance;

  Future<ContractDocument> uploadImage({
    required String contractId,
    required XFile image,
  }) async {
    final user = _auth.currentUser;
    if (contractId.trim().isEmpty) {
      throw ArgumentError.value(
          contractId, 'contractId', 'Contract ID is required.');
    }

    final extension = image.name.split('.').last.toLowerCase();
    final contentType = switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => throw FormatException(
          'Only JPEG, PNG, and WebP contract images are supported.'),
    };
    final bytes = await image.readAsBytes();
    if (bytes.isEmpty || bytes.length > maxDocumentSizeBytes) {
      throw FormatException(
          'Contract images must be between 1 byte and 10 MB.');
    }

    final documentId = _uuid.v4();
    final localFile = await _localFileFor(
      documentId,
      contractId: contractId,
      extension: extension,
    );
    await localFile.parent.create(recursive: true);
    await localFile.writeAsBytes(bytes, flush: true);

    final isOnline = user != null &&
        (await Connectivity().checkConnectivity())
            .any((result) => result != ConnectivityResult.none);
    if (!isOnline) {
      return ContractDocument(
        id: documentId,
        ownerId: user?.uid ?? '',
        storagePath: '',
        fileName: image.name,
        contentType: contentType,
        sizeBytes: bytes.length,
        uploadedAt: DateTime.now(),
        localPath: localFile.path,
      );
    }

    final path =
        'users/${user.uid}/contracts/${Uri.encodeComponent(contractId)}/documents/$documentId.$extension';
    await _storage.ref(path).putData(
          bytes,
          SettableMetadata(
            contentType: contentType,
            customMetadata: {'contractId': contractId},
          ),
        );

    return ContractDocument(
      id: documentId,
      ownerId: user.uid,
      storagePath: path,
      fileName: image.name,
      contentType: contentType,
      sizeBytes: bytes.length,
      uploadedAt: DateTime.now(),
      localPath: localFile.path,
    );
  }

  Future<Uint8List> loadImage(ContractDocument document) async {
    final localFile = document.localPath?.isNotEmpty == true
        ? File(document.localPath!)
        : await _localFileFor(document.id);
    if (await localFile.exists()) {
      final bytes = await localFile.readAsBytes();
      if (bytes.isNotEmpty) return bytes;
    }
    if (document.storagePath.isEmpty) {
      throw StateError('This contract image is only available on this device.');
    }
    _requireOwnerPath(document);
    final bytes =
        await _storage.ref(document.storagePath).getData(maxDocumentSizeBytes);
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Contract image is empty or unavailable.');
    }
    await localFile.parent.create(recursive: true);
    await localFile.writeAsBytes(bytes, flush: true);
    return bytes;
  }

  Future<ContractDocument> uploadPendingDocument({
    required String contractId,
    required ContractDocument document,
  }) async {
    if (document.storagePath.isNotEmpty) return document;
    final user = _auth.currentUser;
    if (user == null) return document;
    final isOnline = (await Connectivity().checkConnectivity())
        .any((result) => result != ConnectivityResult.none);
    if (!isOnline) return document;
    if (document.localPath == null || document.localPath!.isEmpty) {
      throw StateError('The local copy of this contract image is unavailable.');
    }

    final localFile = File(document.localPath!);
    if (!await localFile.exists()) {
      throw StateError('The local copy of this contract image is unavailable.');
    }
    final bytes = await localFile.readAsBytes();
    if (bytes.isEmpty || bytes.length > maxDocumentSizeBytes) {
      throw FormatException('The local contract image is empty or too large.');
    }
    final extension = document.fileName.split('.').last.toLowerCase();
    final path =
        'users/${user.uid}/contracts/${Uri.encodeComponent(contractId)}/documents/${document.id}.$extension';
    await _storage.ref(path).putData(
          bytes,
          SettableMetadata(
            contentType: document.contentType,
            customMetadata: {'contractId': contractId},
          ),
        );
    return ContractDocument(
      id: document.id,
      ownerId: user.uid,
      storagePath: path,
      fileName: document.fileName,
      contentType: document.contentType,
      sizeBytes: bytes.length,
      uploadedAt: document.uploadedAt,
      localPath: document.localPath,
    );
  }

  Future<String> getDownloadUrl(ContractDocument document) {
    if (document.storagePath.isEmpty) {
      throw StateError('This contract image has not been uploaded yet.');
    }
    _requireOwnerPath(document);
    return _storage.ref(document.storagePath).getDownloadURL();
  }

  Future<void> deleteDocument(ContractDocument document) async {
    if (document.storagePath.isNotEmpty) {
      _requireOwnerPath(document);
      await _storage.ref(document.storagePath).delete();
    }
    final localFile = document.localPath?.isNotEmpty == true
        ? File(document.localPath!)
        : await _localFileFor(document.id);
    if (await localFile.exists()) await localFile.delete();
  }

  Future<File> _localFileFor(
    String documentId, {
    String? contractId,
    String? extension,
  }) async {
    final directory = await getApplicationDocumentsDirectory();
    final contractDirectory = contractId == null
        ? Directory('${directory.path}${Platform.pathSeparator}contracts')
        : Directory(
            '${directory.path}${Platform.pathSeparator}contracts${Platform.pathSeparator}${Uri.encodeComponent(contractId)}',
          );
    return File(
      '${contractDirectory.path}${Platform.pathSeparator}$documentId${extension == null ? '' : '.$extension'}',
    );
  }

  void _requireOwnerPath(ContractDocument document) {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('Sign in to access contract documents.');
    }
    if (document.storagePath.isEmpty ||
        document.ownerId != user.uid ||
        !document.storagePath.startsWith('users/${user.uid}/contracts/')) {
      throw StateError('This contract document does not belong to this user.');
    }
  }
}
