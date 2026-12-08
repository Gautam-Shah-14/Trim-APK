import 'package:get/get.dart';

import '../data/models.dart';
import '../data/repositories.dart';
import '../features/auth/email_otp_page.dart';
import '../features/auth/login_page.dart';
import '../features/auth/mfa_challenge_page.dart';
import '../features/auth/signup_page.dart';
import '../features/booking/booking_flow_controller.dart';
import '../features/booking/booking_flow_page.dart';
import '../features/booking/ticket_page.dart';
import '../features/home/shell_page.dart';
import '../features/profile/about_page.dart';
import '../features/salon/salon_controller.dart';
import '../features/salon/salon_page.dart';
import '../features/splash/onboarding_page.dart';
import '../features/splash/splash_page.dart';
import '../features/studio/camera_guide_controller.dart';
import '../features/studio/camera_guide_page.dart';
import '../features/studio/style_detail_page.dart';
import '../features/studio/style_studio_controller.dart';
import '../services/services.dart';
import '../studio/face_shape.dart';

class Routes {
  static const splash = '/';
  static const onboarding = '/onboarding';
  static const login = '/login';
  static const signup = '/signup';
  static const home = '/home';
  static const salon = '/salon';
  static const book = '/book';
  static const ticket = '/ticket';
  static const styleDetail = '/style';
  static const about = '/about';
  static const legal = '/legal';
  static const emailOtp = '/email-otp';
  static const mfaChallenge = '/mfa-challenge';
  static const cameraGuide = '/camera-guide';
}

class BookArgs {
  final SalonDetail salon;
  final List<String> preselected;
  const BookArgs(this.salon, this.preselected);
}

class AppPages {
  static final pages = <GetPage<dynamic>>[
    GetPage(name: Routes.splash, page: () => const SplashPage()),
    GetPage(name: Routes.onboarding, page: () => const OnboardingPage()),
    GetPage(name: Routes.login, page: () => const LoginPage()),
    GetPage(name: Routes.signup, page: () => const SignupPage()),
    GetPage(name: Routes.home, page: () => const ShellPage()),
    GetPage(
      name: Routes.salon,
      page: () => const SalonPage(),
      binding: BindingsBuilder(() {
        final id = Get.arguments as String;
        Get.lazyPut(() => SalonController(Get.find<DiscoverRepository>(), id), tag: id);
      }),
    ),
    GetPage(
      name: Routes.book,
      page: () => const BookingFlowPage(),
      binding: BindingsBuilder(() {
        final a = Get.arguments as BookArgs;
        Get.put(BookingFlowController(
          discover: Get.find<DiscoverRepository>(),
          bookings: Get.find<BookingRepository>(),
          salon: a.salon,
          preselected: a.preselected,
        ));
      }),
    ),
    GetPage(name: Routes.ticket, page: () => const TicketPage()),
    GetPage(name: Routes.styleDetail, page: () => const StyleDetailPage()),
    GetPage(name: Routes.about, page: () => const AboutPage()),
    GetPage(name: Routes.legal, page: () => const LegalPage()),
    GetPage(name: Routes.emailOtp, page: () => const EmailOtpPage()),
    GetPage(name: Routes.mfaChallenge, page: () => const MfaChallengePage()),
    GetPage(
      name: Routes.cameraGuide,
      page: () => const CameraGuidePage(),
      binding: BindingsBuilder(() {
        Get.put(CameraGuideController(
          analyzer: MediaPipeFaceAnalysisService(),
          gate: const QualityGate(),
          onCaptured: (path) {
            Get.back();
            Get.find<StyleStudioController>().analyze(path);
          },
        ));
      }),
    ),
  ];
}
