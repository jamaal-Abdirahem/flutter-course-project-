import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class FirebaseService {
  // ==========================================
  // CONFIGURATION: COPY-PASTE YOUR WEB APP SETTINGS HERE
  // ==========================================
  // You can get these settings from: Firebase Console -> Project Settings -> General -> Your Apps -> Web App
  static const String apiKey = 'AIzaSyD_mS5WTEbpwuQ-rBbcAQD11DRCqJtBMb8';
  static const String appId = '1:1012231969185:web:2fdb124a4f8052e45813e0';
  static const String messagingSenderId = '1012231969185';
  static const String projectId = 'fluttercourseproject-eb820';
  static const String authDomain = 'fluttercourseproject-eb820.firebaseapp.com';
  static const String storageBucket = 'fluttercourseproject-eb820.firebasestorage.app';

  static bool _isInitialized = false;

  /// Check if Firebase is fully initialized and operational
  static bool get isConnected => _isInitialized && isConfigured;

  /// Check if the configuration keys are configured (i.e. not default placeholders)
  static bool get isConfigured {
    return apiKey != 'YOUR_API_KEY' && apiKey.isNotEmpty;
  }

  /// Initialize Firebase using inline web configurations
  static Future<bool> connect() async {
    if (!isConfigured) {
      print('⚠️ Firebase is not configured. Run in Local Fallback Mode.');
      _isInitialized = false;
      return false;
    }

    try {
      print('Initializing Firebase app with inline config...');
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: apiKey,
          appId: appId,
          messagingSenderId: messagingSenderId,
          projectId: projectId,
          authDomain: authDomain,
          storageBucket: storageBucket,
        ),
      );
      _isInitialized = true;
      print('🟢 Firebase Initialized Successfully!');
      return true;
    } catch (e) {
      _isInitialized = false;
      print('🔴 Firebase Initialization Failed: $e');
      print('⚠️ Running in Local Fallback Mode (using SharedPreferences)');
      return false;
    }
  }

  // ==========================================
  // AUTHENTICATION API
  // ==========================================

  /// Register a new user in Firebase Auth and Firestore profile
  /// Returns null on success, or an error message on failure
  static Future<String?> signUp(String email, String password, String name) async {
    if (!isConnected) return "Firebase is not connected.";
    try {
      final normalizedEmail = email.trim().toLowerCase();
      
      // 1. Create user in Firebase Authentication
      final userCredential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );

      if (userCredential.user != null) {
        // 2. Save user profile document in Cloud Firestore
        await FirebaseFirestore.instance
            .collection('users')
            .doc(normalizedEmail)
            .set({
              'email': normalizedEmail,
              'name': name.trim(),
              'createdAt': DateTime.now().toIso8601String(),
            });
        return null;
      }
      return "Failed to create user session.";
    } on FirebaseAuthException catch (e) {
      print('Firebase AuthException during SignUp: ${e.code} - ${e.message}');
      switch (e.code) {
        case 'email-already-in-use':
          return 'This email address is already in use.';
        case 'weak-password':
          return 'The password is too weak (minimum 6 characters).';
        case 'invalid-email':
          return 'The email address is invalid.';
        case 'operation-not-allowed':
          return 'Email/password authentication is not enabled in Firebase Console.';
        default:
          return e.message ?? 'An authentication error occurred.';
      }
    } catch (e) {
      print('Error during Firebase SignUp: $e');
      return e.toString();
    }
  }

  /// Authenticate user via Firebase Auth
  /// Returns null on success, or an error message on failure
  static Future<String?> login(String email, String password) async {
    if (!isConnected) return "Firebase is not connected.";
    try {
      final normalizedEmail = email.trim().toLowerCase();
      final userCredential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
      if (userCredential.user != null) {
        return null;
      }
      return "Failed to sign in.";
    } on FirebaseAuthException catch (e) {
      print('Firebase AuthException during Login: ${e.code} - ${e.message}');
      switch (e.code) {
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'Invalid email or password.';
        case 'invalid-email':
          return 'The email address is invalid.';
        case 'user-disabled':
          return 'This user account has been disabled.';
        default:
          return e.message ?? 'An authentication error occurred.';
      }
    } catch (e) {
      print('Error during Firebase Login: $e');
      return e.toString();
    }
  }

  /// Sign out the current user session
  static Future<void> logout() async {
    if (!isConnected) return;
    try {
      await FirebaseAuth.instance.signOut();
    } catch (e) {
      print('Error during Firebase SignOut: $e');
    }
  }

  /// Fetch currently logged in user email
  static Future<String?> getCurrentUserEmail() async {
    if (!isConnected) return null;
    return FirebaseAuth.instance.currentUser?.email;
  }

  /// Fetch currently logged in user profile name from Firestore
  static Future<String?> getCurrentUserName(String email) async {
    if (!isConnected) return null;
    try {
      final normalizedEmail = email.trim().toLowerCase();
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(normalizedEmail)
          .get();
      if (doc.exists) {
        return doc.data()?['name'] as String?;
      }
      return null;
    } catch (e) {
      print('Error fetching user profile from Firestore: $e');
      return null;
    }
  }

  // ==========================================
  // HABITS SYNC API
  // ==========================================

  /// Load user habits from Cloud Firestore
  static Future<List<Map<String, dynamic>>?> getHabits(String email) async {
    if (!isConnected) return null;
    try {
      final normalizedEmail = email.trim().toLowerCase();
      final querySnapshot = await FirebaseFirestore.instance
          .collection('habits')
          .where('userEmail', isEqualTo: normalizedEmail)
          .get();

      final List<Map<String, dynamic>> list = [];
      for (var doc in querySnapshot.docs) {
        final data = doc.data();
        // Keep document reference ID if needed, but match standard schema
        list.add(data);
      }
      return list;
    } catch (e) {
      print('Error loading habits from Firestore: $e');
      return null;
    }
  }

  /// Save/sync habits list to Cloud Firestore (atomic batch overwrite)
  static Future<void> saveHabits(String email, List<Map<String, dynamic>> habits) async {
    if (!isConnected) return;
    try {
      final normalizedEmail = email.trim().toLowerCase();
      final firestore = FirebaseFirestore.instance;
      final batch = firestore.batch();

      // 1. Fetch and delete existing habits for this user
      final querySnapshot = await firestore
          .collection('habits')
          .where('userEmail', isEqualTo: normalizedEmail)
          .get();

      for (var doc in querySnapshot.docs) {
        batch.delete(doc.reference);
      }

      // 2. Write new list of habits
      for (var habit in habits) {
        final docRef = firestore.collection('habits').doc();
        final data = Map<String, dynamic>.from(habit);
        data['userEmail'] = normalizedEmail;
        batch.set(docRef, data);
      }

      // Commit transaction atomically
      await batch.commit();
      print('Synchronized ${habits.length} habits with Cloud Firestore for $normalizedEmail');
    } catch (e) {
      print('Error syncing habits with Cloud Firestore: $e');
    }
  }
}
