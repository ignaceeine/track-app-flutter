import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app/app.dart';
import 'core/database/app_database.dart';
import 'core/services/sync_service.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/colis/data/colis_repository.dart';
import 'firebase_options.dart';

Future<void> main() async {
  // Doit être appelé en premier — dotenv et Sentry en ont besoin
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');

  await SentryFlutter.init(
    (options) {
      options.dsn = dotenv.env['SENTRY_DSN']!;
      options.environment = kDebugMode ? 'debug' : 'production';
      options.tracesSampleRate = kDebugMode ? 0.0 : 1.0;
      options.attachStacktrace = true;
    },
    appRunner: _bootstrap,
  );
}

Future<void> _bootstrap() async {

  // Initialisation simultanée de Supabase et Firebase
  await (
    Supabase.initialize(
      url: dotenv.env['SUPABASE_URL']!,
      anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
    ),
    Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    ),
  ).wait;

  // ── Crashlytics ─────────────────────────────────────────────────────────────
  // Désactivé en debug pour ne pas polluer le dashboard avec les erreurs de dev
  await FirebaseCrashlytics.instance
      .setCrashlyticsCollectionEnabled(!kDebugMode);

  // Capture toutes les erreurs Flutter (widgets, rendering, etc.)
  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;

  // Capture les erreurs async non gérées (Future, Isolate, etc.)
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };
  // ────────────────────────────────────────────────────────────────────────────

  // Persistance offline Firestore (Firebase gère la sync automatiquement)
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );

  // Initialiser la base de données Drift locale (crée le fichier SQLite si absent)
  AppDatabase.instance;
  debugPrint('[AppDatabase] Base SQLite Drift initialisée');

  await _applyRemoteConfig();

  // Démarrer le service de sync Supabase offline (utilise Drift pour la queue)
  SyncService.instance.start();

  // Démarrer la synchronisation Firebase → Drift en arrière-plan
  ColisRepository().startFirebaseSync();

  runApp(const App());
}


Future<void> _applyRemoteConfig() async {
  final remoteConfig = FirebaseRemoteConfig.instance;

  await remoteConfig.setConfigSettings(RemoteConfigSettings(
    fetchTimeout: const Duration(seconds: 10),
    minimumFetchInterval:
        kDebugMode ? Duration.zero : const Duration(hours: 1),
  ));

  await remoteConfig.setDefaults({'primary_provider': 'supabase'});

  try {
    await remoteConfig.fetchAndActivate();
  } catch (e) {
    debugPrint('[RemoteConfig] Fetch échoué : $e');
  }

  final primary = remoteConfig.getString('primary_provider');
  debugPrint('[RemoteConfig] primary_provider = "$primary"');

  AuthRepository.providerOrder = primary == 'firebase'
      ? [AuthProviderType.firebase, AuthProviderType.supabase]
      : [AuthProviderType.supabase, AuthProviderType.firebase];

  debugPrint('[RemoteConfig] providerOrder = ${AuthRepository.providerOrder}');
}
