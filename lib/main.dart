import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:hive/hive.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart' hide Transaction;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'firebase_options.dart'; // Import generated options

// Models
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/models/transaction_model.dart';
import 'package:account_app/core/models/transaction_item_model.dart'; // Added import for TransactionItemAdapter
import 'package:account_app/core/models/category_model.dart';
import 'package:account_app/core/models/profession_model.dart';
import 'package:account_app/core/models/notification_model.dart';
import 'package:account_app/core/models/dispute_model.dart';

// Services
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/database/profile_service.dart';
import 'package:account_app/core/services/auth_service.dart'; // Added AuthService
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/theme_service.dart';
import 'package:account_app/core/services/auto_sync_service.dart';
import 'package:account_app/core/services/notification_service.dart';
import 'package:account_app/core/services/firebase_service.dart';
import 'package:account_app/core/services/balance_service.dart';
import 'package:account_app/core/services/pdf_service.dart';
import 'package:account_app/core/services/excel_service.dart'; // Added ExcelService
import 'package:account_app/core/services/backup_service.dart';
import 'package:account_app/core/services/stock_service.dart';
import 'package:account_app/core/services/contract_service.dart';
import 'package:account_app/core/services/worker_service.dart';
import 'package:account_app/core/services/worker_payroll_service.dart';
import 'package:account_app/core/services/security_service.dart';
import 'package:account_app/core/services/offline_queue_service.dart';
import 'package:account_app/core/services/settings_service.dart';
import 'package:account_app/core/services/play_store_update_service.dart';
import 'package:account_app/core/widgets/profile_info_widget.dart';
import 'package:account_app/core/widgets/startup_loading_gallery.dart';
import './helpers/migration_helper.dart'; // ✅ یہ import کریں

// Screens
import 'package:account_app/features/settings/login_screen.dart';
import 'package:account_app/features/accounts/party_list_screen.dart';
import 'package:account_app/features/settings/master_profile_screen.dart'; // Updated
import 'package:account_app/features/accounts/add_party_screen.dart';
import 'package:account_app/features/accounts/reports_screen.dart';
import 'package:account_app/features/professions/professions_screen.dart';
import 'package:account_app/features/accounts/add_transaction_screen.dart';
import 'package:account_app/features/settings/app_lock_gate.dart';
import 'package:account_app/features/dashboard/app_shell_screen.dart';
import 'package:account_app/core/theme/app_theme.dart'; // نئی تھیم فائل شامل کی

// Localization
import 'l10n/app_localizations.dart';

// Pre-cache helper
void _precacheAvatars() {
  final List<String> avatars = [
    'assets/avatars/avatar.svg',
    for (int i = 1; i <= 7; i++) 'assets/avatars/avatar ($i).svg',
  ];
  for (final path in avatars) {
    final loader = SvgAssetLoader(path);
    svg.cache.putIfAbsent(loader.cacheKey(null), () => loader.loadBytes(null));
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _precacheAvatars();

  // Load environment variables
  try {
    await dotenv.load(fileName: ".env");
    print("Environment variables loaded successfully");
  } catch (e) {
    print("Error loading .env file: $e");
  }

  try {
    // Initialize Hive
    await Hive.initFlutter();

    // Register Hive adapters
    Hive.registerAdapter(AccountAdapter());
    Hive.registerAdapter(TransactionAdapter());
    Hive.registerAdapter(
        TransactionItemAdapter()); // ✅ Register TransactionItemAdapter (TypeId 20)
    Hive.registerAdapter(CategoryAdapter());
    Hive.registerAdapter(CategoryTypeAdapter());
    Hive.registerAdapter(ProfessionAdapter());
    Hive.registerAdapter(
        ProfessionCategoryAdapter()); // ✅ Register the new adapter
    Hive.registerAdapter(AppNotificationAdapter());
    Hive.registerAdapter(NotificationTypeAdapter());
    Hive.registerAdapter(DisputeAdapter());
    Hive.registerAdapter(DisputeMessageAdapter());

    // Initialize Firebase using DefaultFirebaseOptions
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      print("Firebase Initialized Successfully with DefaultOptions");
    } catch (e) {
      print("Firebase Initialization Failed: $e");
    }

    // Open Hive boxes
    final accountsBox = await Hive.openBox<Account>('accounts');
    final transactionsBox = await Hive.openBox<Transaction>('transactions');
    await Hive.openBox<Category>('categories');
    final professionsBox = await Hive.openBox<Profession>('professions');
    await Hive.openBox('settings');

    try {
      // 🔥 Run migrations before app starts
      print("🚀 App starting - Running migrations...");
      await MigrationHelper.runAllMigrations(
        accountsBox: accountsBox,
        transactionsBox: transactionsBox,
        professionsBox: professionsBox,
      );
      print("✅ Migrations completed");

      // Optional: Check database health
      final health = await MigrationHelper.checkDatabaseHealth(
        professionsBox: professionsBox,
      );
      print("📊 Database Health: ${health['status']}");

      if (health['issues'].isNotEmpty) {
        print("⚠️ Issues found: ${health['issues']}");
      }
    } catch (e) {
      print("❌ Migration/Health check failed: $e");
      // Continue anyway - app should still work
    }

    // Set preferred orientations
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);

    // Set system UI overlay style
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ));
  } catch (e) {
    print("Critical Initialization Error: $e");
  }

  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => DatabaseService()),
        ChangeNotifierProvider(
            create: (_) => AuthService()), // Added AuthService provider
        ChangeNotifierProvider(create: (_) => LanguageService()),
        ChangeNotifierProvider(create: (_) => ThemeService()),
        ChangeNotifierProvider(create: (_) => AutoSyncService()),
        ChangeNotifierProvider(create: (_) => NotificationService()),
        ChangeNotifierProvider(create: (_) => FirebaseService()),
        ChangeNotifierProvider(create: (_) => BalanceService()),
        ChangeNotifierProvider(create: (_) => PdfService()),
        ChangeNotifierProvider(
            create: (_) => ExcelService()), // Added ExcelService provider
        ChangeNotifierProvider(create: (_) => BackupService()),
        ChangeNotifierProvider(create: (_) => StockService()),
        ChangeNotifierProvider(create: (_) => SecurityService()),
        ChangeNotifierProvider(create: (_) => OfflineQueueService()),
        ChangeNotifierProvider(create: (_) => ContractService()),
        ChangeNotifierProvider(create: (_) => WorkerService()),
        ChangeNotifierProvider(create: (_) => WorkerPayrollService()),
        ChangeNotifierProvider(
            create: (_) => SettingsService()..loadSettings()),
      ],
      child: Consumer2<LanguageService, ThemeService>(
        child: AppWrapper(),
        builder: (context, languageService, themeService, child) {
          return MaterialApp(
            title: 'کاروباری ساتھی',
            debugShowCheckedModeBanner: false,
            // Theme Configuration
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeService.themeMode,

            // Localization Configuration
            locale: languageService.currentLocale,
            supportedLocales: const [
              Locale('en', ''),
              Locale('ur', ''),
            ],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],

            // RTL/LTR Support
            builder: (context, restChild) {
              final mediaQueryData = MediaQuery.of(context);

              return MediaQuery(
                data: mediaQueryData.copyWith(
                  // Lock text scale to exactly 1.0 to prevent "Zoom" issues
                  textScaler: const TextScaler.linear(1.0),
                ),
                child: Directionality(
                  textDirection: languageService.textDirection,
                  child: SafeArea(
                    top: false,
                    bottom: true,
                    left: false,
                    right: false,
                    child: AppLockGate(child: restChild!),
                  ),
                ),
              );
            },

            home: child,

            routes: {
              '/dashboard': (context) => const PartyListScreen(),
              '/login': (context) => LoginScreen(),
              '/profileSetup': (context) =>
                  const MasterProfileScreen(), // Updated
              '/addParty': (context) => AddPartyScreen(),
              '/reports': (context) => ReportsScreen(),
              '/professions': (context) => ProfessionsScreen(),
              '/addTransaction': (context) => AddTransactionScreen(),
            },
          );
        },
      ),
    );
  }
}

class AppWrapper extends StatefulWidget {
  @override
  _AppWrapperState createState() => _AppWrapperState();
}

class _AppWrapperState extends State<AppWrapper> with WidgetsBindingObserver {
  bool _isLoading = true;
  bool _needsLogin = true;
  bool _needsProfileSetup = false;
  bool _isCheckingPlayStoreUpdate = false;
  DateTime? _lastPlayStoreUpdateCheck;
  StreamSubscription<User?>? _authSubscription;
  final PlayStoreUpdateService _playStoreUpdateService =
      PlayStoreUpdateService();

  // Colors for loading screen (Matches AppTheme)
  final Color _themeColor = const Color(0xFF123248); // AppTheme.darkColor
  final Color _greyColor =
      const Color(0xFF607D8B); // AppTheme.slateColor (Grey)

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeApp();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    unawaited(_playStoreUpdateService.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkPlayStoreUpdate());
      if (FirebaseAuth.instance.currentUser != null) {
        unawaited(_checkAutoBackup());
      }
    }
  }

  Future<void> _checkPlayStoreUpdate() async {
    if (_isCheckingPlayStoreUpdate) return;
    final now = DateTime.now();
    if (_lastPlayStoreUpdateCheck != null &&
        now.difference(_lastPlayStoreUpdateCheck!) < const Duration(hours: 6)) {
      return;
    }

    _isCheckingPlayStoreUpdate = true;
    _lastPlayStoreUpdateCheck = now;
    try {
      await _playStoreUpdateService.checkForUpdate();
    } finally {
      _isCheckingPlayStoreUpdate = false;
    }
  }

  Future<void> _checkAutoBackup() async {
    try {
      await Provider.of<BackupService>(context, listen: false)
          .autoBackupIfNeeded();
    } catch (e) {
      debugPrint('Automatic backup failed: $e');
    }
  }

  Future<void> _initializeApp() async {
    // Set a maximum timeout for initialization to prevent hanging on loading screen
    bool isTimedOut = false;
    Future.delayed(const Duration(seconds: 8), () {
      if (mounted && _isLoading) {
        print("Initialization timed out, proceeding anyway...");
        setState(() {
          isTimedOut = true;
          _isLoading = false;
        });
      }
    });

    try {
      // Listen to Auth State Changes
      _authSubscription =
          FirebaseAuth.instance.authStateChanges().listen((user) {
        if (mounted) {
          if (user == null) {
            setState(() {
              _needsLogin = true;
              _needsProfileSetup = false;
            });
          } else if (_isLoading) {
            setState(() => _needsLogin = false);
          }
        }
      });

      // Initialize the quiet activity feed service.
      Provider.of<NotificationService>(context, listen: false);

      // 1. Initialize Database Service fully
      final databaseService =
          Provider.of<DatabaseService>(context, listen: false);
      if (!databaseService.isInitialized) {
        await databaseService.init().timeout(const Duration(seconds: 15));
      }

      // 2. Check Login Status
      final user = FirebaseAuth.instance.currentUser;

      if (user != null) {
        _needsLogin = false;
        final firestore = FirebaseFirestore.instance;
        final userRef = firestore.collection('users').doc(user.uid);
        final userDoc = await userRef.get().timeout(const Duration(seconds: 8));
        final userData = userDoc.data() ?? <String, dynamic>{};
        if (userData['isDeactivated'] == true) {
          try {
            await databaseService.prepareForLogout();
          } catch (error, stackTrace) {
            debugPrint('Failed to clear data for deactivated session: $error');
            debugPrintStack(stackTrace: stackTrace);
          }
          ProfileService.clearCache();
          await FirebaseAuth.instance.signOut();
          _needsLogin = true;
          _needsProfileSetup = false;
        } else {
          if (!userDoc.exists) {
            await userRef.set({
              'uid': user.uid,
              'phoneNumber': user.phoneNumber,
              'displayName': user.displayName,
            });
          }
          databaseService
            ..stopRealtimeSync()
            ..startRealtimeSync();
          final storedName =
              userData['displayName'] ?? userData['name'] ?? user.displayName;
          _needsProfileSetup =
              storedName == null || storedName.toString().trim().isEmpty;
          try {
            await firestore
                .collection('public_profiles')
                .doc(user.uid)
                .set(
                  ProfileService.publicProfileData(
                    uid: user.uid,
                    userData: {
                      ...userData,
                      'uid': user.uid,
                      'phoneNumber':
                          userData['phoneNumber'] ?? user.phoneNumber,
                      'displayName': userData['displayName'] ??
                          userData['name'] ??
                          user.displayName,
                    },
                    verifiedPhoneNumber: user.phoneNumber,
                  ),
                )
                .timeout(const Duration(seconds: 8));
          } catch (error) {
            debugPrint('Public profile sync failed: $error');
          }
          // 3. Auto Restore from Cloud (with timeout)
          try {
            await databaseService
                .fetchFromFirebase()
                .timeout(const Duration(seconds: 10));
          } catch (e) {
            print("Auto restore failed or timed out: $e");
          }
        }
      } else {
        _needsLogin = true;
      }
    } catch (e) {
      print("Initialization Error: $e");
    }

    if (FirebaseAuth.instance.currentUser != null) {
      unawaited(_checkAutoBackup());
    }

    if (mounted && !isTimedOut) {
      setState(() {
        _isLoading = false;
      });
    }
    unawaited(_checkPlayStoreUpdate());
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return _buildLoadingScreen();
    }

    // 1. Check Login
    if (_needsLogin) {
      return LoginScreen();
    }

    if (_needsProfileSetup) {
      return const MasterProfileScreen();
    }

    return AppShellScreen(key: AppShellScreen.navigationKey);
  }

  Widget _buildLoadingScreen() {
    final languageService = Provider.of<LanguageService>(context);
    final isUrdu = languageService.isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : null;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppTheme.slateColor, AppTheme.verifiedGold],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
          Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                    'assets/images/icons/zalooq.png',
                    width: 120,
                    height: 120,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return const Icon(Icons.account_balance_wallet,
                          size: 80, color: Colors.white70);
                    },
                  ),
                  const SizedBox(height: 40),
                  UrduAwareText(
                    isUrdu ? 'کاروباری ساتھی' : 'Karobari Sathi',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      fontFamily: fontFamily,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 15),
                  UrduAwareText(
                    isUrdu ? 'ڈیٹا لوڈ ہو رہا ہے...' : 'Loading Data...',
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.white.withValues(alpha: 0.5),
                      fontFamily: fontFamily,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Consumer2<DatabaseService, StockService>(
                    builder: (context, databaseService, stockService, _) {
                      final parties = databaseService
                          .getAccounts()
                          .where((account) =>
                              account.isActive &&
                              account.category.trim().toLowerCase() !=
                                  'partner')
                          .take(3)
                          .toList();
                      final items = stockService.items
                          .where((item) => !item.isArchived)
                          .take(3)
                          .toList();
                      final partyImages = parties
                          .map(
                            (party) => ProfileInfoWidget(
                              name: party.name,
                              phone: '',
                              profileImage: party.profileImage,
                              showText: false,
                              customSize: 32,
                              borderRadius: 8,
                            ),
                          )
                          .toList();
                      final itemImages = items.map((item) {
                        final images = item.allImages;
                        return StartupLoadingPhoto(
                          imagePath: images.isEmpty ? null : images.first,
                          placeholderIcon: Icons.inventory_2_outlined,
                        );
                      }).toList();

                      if (partyImages.isEmpty) {
                        partyImages.add(
                          const ProfileInfoWidget(
                            name: '',
                            phone: '',
                            profileImage: 'assets/avatars/avatar.svg',
                            showText: false,
                            customSize: 32,
                            borderRadius: 8,
                          ),
                        );
                      }
                      if (itemImages.isEmpty) {
                        itemImages.add(
                          const StartupLoadingPhoto(
                            imagePath: null,
                            placeholderIcon: Icons.inventory_2_outlined,
                          ),
                        );
                      }

                      final thumbnails = <Widget>[];
                      for (var index = 0;
                          index < partyImages.length ||
                              index < itemImages.length;
                          index++) {
                        if (index < partyImages.length) {
                          thumbnails.add(partyImages[index]);
                        }
                        if (index < itemImages.length) {
                          thumbnails.add(itemImages[index]);
                        }
                      }

                      return StartupLoadingGallery(images: thumbnails);
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }
}
