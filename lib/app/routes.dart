/// Named route constants covering the 19-screen app map and deep links.
abstract final class AppRoutes {
  static const String today = '/today';
  static const String timeline = '/timeline';
  static const String costs = '/costs';
  static const String pets = '/pets';

  static const String onboarding = '/onboarding';
  static const String addPet = '/pets/add';
  static const String petProfile = '/pets/:petId';
  static const String moreEventTypes = '/events/more';
  static const String reminders = '/reminders';
  static const String memories = '/memories';
  static const String vetSummary = '/passport/summary';
  static const String household = '/household';
  static const String joinHousehold = '/join/:code';
  static const String signIn = '/auth';
  static const String settings = '/settings';
  static const String subcategories = '/settings/subcategories';
  static const String paywall = '/paywall';
}
