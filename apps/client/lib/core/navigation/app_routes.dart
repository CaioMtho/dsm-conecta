abstract final class AppRoutes {
  static const String home = '/';
  static const String curriculum = '/matriz';
  static const String projects = '/projetos';
  static const String projectDetail = '/projetos/:id';
  static const String testimonials = '/depoimentos';
  static const String events = '/eventos';
  static const String eventDetail = '/eventos/:id';
  static const String contact = '/duvidas';
  static const String quiz = '/quiz';
  static const String publicMetrics = '/metricas';
  static const String privacy = '/privacidade';
  static const String designSystemGallery = '/debug/design-system';

  static const String adminLogin = '/admin/login';
  static const String adminDashboard = '/admin/dashboard';
  static const String adminContent = '/admin/conteudo';
  static const String adminMessages = '/admin/duvidas';
  static const String adminUsers = '/admin/usuarios';

  static String projectDetailPath(String id) => '/projetos/$id';
  static String eventDetailPath(String id) => '/eventos/$id';
}
