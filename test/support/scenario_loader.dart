import 'package:rondon/core/utils/database_seeder.dart';
import 'package:rondon/core/utils/seed_scenario.dart';

Future<void> loadScenario(SeedScenario scenario, {DateTime? anchor}) {
  return DatabaseSeeder.load(scenario, anchor: anchor);
}
