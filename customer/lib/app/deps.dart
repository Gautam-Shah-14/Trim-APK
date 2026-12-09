import 'package:flutter/services.dart' show rootBundle;
import 'package:get/get.dart';

import '../core/api_client.dart';
import '../core/token_store.dart';
import '../data/mock_repositories.dart';
import '../data/remote_repositories.dart';
import '../data/repositories.dart';
import '../features/auth/auth_controller.dart';
import '../features/booking/bookings_controller.dart';
import '../features/home/home_controller.dart';
import '../features/profile/profile_controller.dart';
import '../features/studio/style_studio_controller.dart';
import '../services/services.dart';
import 'config.dart';
import '../notifications/background_sync.dart';
import '../notifications/local_notification_scheduler.dart';
import '../notifications/notification_reconciler.dart';
import '../notifications/notification_service.dart';

/// Wires repositories (remote or mock), services and app-wide controllers.
class Deps {
  static Future<String> _bundledHairstyles() =>
      rootBundle.loadString('assets/data/hairstyles.json');

  static Future<void> init({bool? useMock, String? baseUrl}) async {
    final mock = useMock ?? AppConfig.useMock;
    final store = PrefsStore();
    Get.put<KeyValueStore>(store, permanent: true);
    Get.put<LocationService>(GeolocatorLocationService(), permanent: true);
    Get.put<PhotoSource>(ImagePickerPhotoSource(), permanent: true);
    Get.put<GallerySaver>(GalGallerySaver(), permanent: true);
    Get.put<UrlOpener>(LauncherUrlOpener(), permanent: true);

    late final AuthRepository auth;
    if (mock) {
      final be = MockBackend();
      auth = MockAuthRepository(be);
      Get.put<DiscoverRepository>(MockDiscoverRepository(be), permanent: true);
      Get.put<BookingRepository>(MockBookingRepository(be), permanent: true);
      Get.put<MediaRepository>(MockMediaRepository(), permanent: true);
      Get.put<HairstyleRepository>(mockHairstyles(_bundledHairstyles), permanent: true);
    } else {
      final api = ApiClient(
        baseUrl: baseUrl ?? AppConfig.apiBaseUrl,
        tokens: SecureTokenStore(),
        onSessionExpired: () {
          if (Get.isRegistered<AuthController>()) AuthController.to.onSessionExpired();
        },
      );
      auth = RemoteAuthRepository(api);
      Get.put<DiscoverRepository>(RemoteDiscoverRepository(api), permanent: true);
      Get.put<BookingRepository>(RemoteBookingRepository(api), permanent: true);
      Get.put<MediaRepository>(RemoteMediaRepository(api), permanent: true);
      Get.put<HairstyleRepository>(
        HairstyleRepositoryImpl(
          api: api,
          loadBundled: _bundledHairstyles,
          readCache: store.read,
          writeCache: store.write,
        ),
        permanent: true,
      );
    }
    Get.put<AuthRepository>(auth, permanent: true);
    final scheduler = Get.put(LocalNotificationScheduler(), permanent: true);
    Get.put<NotificationPermission>(scheduler, permanent: true);
    final notifications = Get.put(
        NotificationService(bookings: Get.find<BookingRepository>(), store: store, scheduler: scheduler),
        permanent: true);
    final authCtl = Get.put(AuthController(auth, store), permanent: true);
    authCtl.onSignedIn = BackgroundSync.register;
    authCtl.onSignedOut = () async {
      await notifications.clearAll();
      await BackgroundSync.cancel();
    };
    final theme = Get.put(ThemeController(store), permanent: true);
    await theme.load();
  }

  /// Controllers for the signed-in shell (created when the shell opens).
  static void initShell() {
    if (!Get.isRegistered<HomeController>()) {
      Get.put(HomeController(Get.find<DiscoverRepository>(), Get.find<LocationService>()));
    }
    if (!Get.isRegistered<BookingsController>()) {
      final notifications = Get.find<NotificationService>();
      Get.put(BookingsController(Get.find<BookingRepository>()))
        // Any booking change (load, confirm, cancel, review) reconciles notifications.
        .onChanged = (list) => notifications.reconcileWith(list).catchError((_) =>
            const ReconcileResult(<int>[], <int>[]));
    }
    if (!Get.isRegistered<StyleStudioController>()) {
      Get.put(StyleStudioController(
        photos: Get.find<PhotoSource>(),
        analyzer: MediaPipeFaceAnalysisService(),
        hairstyles: Get.find<HairstyleRepository>(),
        gallery: Get.find<GallerySaver>(),
      ));
    }
    if (!Get.isRegistered<ProfileController>()) {
      Get.put(ProfileController(
          Get.find<AuthRepository>(), AuthController.to, Get.find<PhotoSource>()));
    }
  }

  static void resetShell() {
    Get.delete<HomeController>(force: true);
    Get.delete<BookingsController>(force: true);
    Get.delete<StyleStudioController>(force: true);
    Get.delete<ProfileController>(force: true);
  }
}
