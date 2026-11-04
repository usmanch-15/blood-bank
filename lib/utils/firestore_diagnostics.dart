import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

void logFirestorePermissionDenied(
  FirebaseException error, {
  required String operation,
  required String path,
  List<String> fields = const [],
}) {
  if (error.code != 'permission-denied') return;
  debugPrint(
    'Firestore permission denied: operation=$operation '
    'path=$path fields=${fields.isEmpty ? 'none' : fields.join(',')}',
  );
}
