import 'dart:io';

import 'package:account_app/core/models/profession_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory hiveDirectory;

  setUpAll(() async {
    hiveDirectory =
        await Directory.systemTemp.createTemp('profession-hive-test-');
    Hive.init(hiveDirectory.path);
    Hive.registerAdapter(ProfessionAdapter());
    Hive.registerAdapter(ProfessionCategoryAdapter());
  });

  tearDownAll(() async {
    await Hive.close();
    await hiveDirectory.delete(recursive: true);
  });

  test('persists season metadata through Hive', () async {
    final box = await Hive.openBox<Profession>('professions');
    final profession = Profession(
      id: 'profession-1',
      name: 'Farmer',
      categories: const ['Seeds'],
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 2),
      imagePaths: const ['/images/field.jpg'],
      milestones: const ['Sowing'],
      startDate: DateTime(2026, 3, 1),
      endDate: DateTime(2026, 9, 1),
    );

    await box.put(profession.id, profession);
    await box.close();

    final restored =
        (await Hive.openBox<Profession>('professions')).get(profession.id);

    expect(restored?.imagePaths, profession.imagePaths);
    expect(restored?.milestones, profession.milestones);
    expect(restored?.startDate, profession.startDate);
    expect(restored?.endDate, profession.endDate);
  });

  test('defaults absent season metadata when reading legacy maps', () {
    final restored = Profession.fromMap({
      'id': 'legacy-profession',
      'name': 'Shopkeeper',
      'categories': <String>[],
      'createdAt': DateTime(2020, 1, 1).toIso8601String(),
      'updatedAt': DateTime(2020, 1, 2).toIso8601String(),
    });

    expect(restored.imagePaths, isEmpty);
    expect(restored.milestones, isEmpty);
    expect(restored.startDate, isNull);
    expect(restored.endDate, isNull);
  });
}
