// lib/firebase_options.dart

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    // For Android platform
    return android;
  }

  static FirebaseOptions get android {
    // Get these values from your google-services.json file
    return const FirebaseOptions(
      apiKey: 'AIzaSyA3557xBJ5slp3H4vb2IFfrLqH4AQKx1go',
      appId: '1:72248586895:android:9e836a226ac42b79bf36fa',
      messagingSenderId: '72248586895',
      projectId: 'btok-2f16e',
      storageBucket: 'btok-2f16e.firebasestorage.app',
    );
  }
}