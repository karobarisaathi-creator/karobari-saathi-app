// lib/core/models/profession_model.dart

import 'package:hive/hive.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:account_app/l10n/app_localizations.dart';

part 'profession_model.g.dart';

@HiveType(typeId: 10)
enum ProfessionCategory {
  @HiveField(0) agriculture,
  @HiveField(1) manufacturing,
  @HiveField(2) services,
  @HiveField(3) retail,
  @HiveField(4) construction,
  @HiveField(5) education,
  @HiveField(6) healthcare,
  @HiveField(7) transportation,
  @HiveField(8) technology,
  @HiveField(9) general,
}

String _legacyProfessionNotes(String? description) {
  if (description == null || description.startsWith('ICON:')) return '';
  return description;
}

@HiveType(typeId: 4)
class Profession {
  @HiveField(0) final String id;
  @HiveField(1) final String name;
  @HiveField(2) final List<String> categories;
  @HiveField(3) final bool? isActive;
  @HiveField(4) final double totalIncome;
  @HiveField(5) final double totalExpense;
  @HiveField(6) final DateTime createdAt;
  @HiveField(7) final DateTime updatedAt;
  @HiveField(8) final String? description;
  @HiveField(9) final double totalProduction;
  @HiveField(10) String productionUnit;
  @HiveField(11) final String season;
  @HiveField(12) final double targetProduction;
  @HiveField(13) final Map<String, double>? budgetLimits;
  @HiveField(14) final String seasonKey;
  @HiveField(15) final double benchmarkCostPerUnit;
  @HiveField(16) final ProfessionCategory categoryType;
  @HiveField(17) final Map<String, dynamic>? customMetrics;
  @HiveField(18) final bool? isMaster;
  @HiveField(19) final String? parentId;
  @HiveField(20, defaultValue: '') final String cropType;
  @HiveField(21, defaultValue: 0.0) final double areaAcres;
  @HiveField(22, defaultValue: 0.0) final double rentPerAcre;
  @HiveField(23, defaultValue: 0.0) final double productionMun;
  @HiveField(24) final String notes;

  // ✨ نئے فیلڈز
  @HiveField(25, defaultValue: []) final List<String> imagePaths;
  @HiveField(26, defaultValue: []) final List<String> milestones;
  @HiveField(27) final DateTime? startDate; // سیزن کا اصل آغاز
  @HiveField(28) final DateTime? endDate;   // سیزن کا اصل اختتام

  Profession({
    required this.id,
    required this.name,
    required this.categories,
    this.isActive = true,
    this.totalIncome = 0.0,
    this.totalExpense = 0.0,
    required this.createdAt,
    required this.updatedAt,
    this.description,
    this.totalProduction = 0.0,
    this.productionUnit = 'unit',
    this.season = '',
    this.targetProduction = 0.0,
    this.budgetLimits,
    this.seasonKey = '',
    this.benchmarkCostPerUnit = 0.0,
    this.categoryType = ProfessionCategory.general,
    this.customMetrics,
    this.isMaster = false,
    this.parentId,
    this.cropType = '',
    this.areaAcres = 0.0,
    this.rentPerAcre = 0.0,
    this.productionMun = 0.0,
    String? notes,
    this.imagePaths = const [],
    this.milestones = const [],
    this.startDate,
    this.endDate,
  }) : notes = notes ?? _legacyProfessionNotes(description);

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'categories': categories,
      'isActive': isActive,
      'totalIncome': totalIncome,
      'totalExpense': totalExpense,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'description': description,
      'totalProduction': totalProduction,
      'productionUnit': productionUnit,
      'season': season,
      'targetProduction': targetProduction,
      'budgetLimits': budgetLimits,
      'seasonKey': seasonKey,
      'benchmarkCostPerUnit': benchmarkCostPerUnit,
      'categoryType': categoryType.name,
      'customMetrics': customMetrics,
      'isMaster': isMaster,
      'parentId': parentId,
      'cropType': cropType,
      'areaAcres': areaAcres,
      'rentPerAcre': rentPerAcre,
      'productionMun': productionMun,
      'notes': notes,
      'imagePaths': imagePaths,
      'milestones': milestones,
      'startDate': startDate?.toIso8601String(),
      'endDate': endDate?.toIso8601String(),
    };
  }

  factory Profession.fromMap(Map<String, dynamic> map) {
    DateTime parseDate(dynamic dateVal) {
      if (dateVal == null) return DateTime.now();
      if (dateVal is Timestamp) return dateVal.toDate();
      if (dateVal is String) return DateTime.parse(dateVal);
      return DateTime.now();
    }

    DateTime? parseNullableDate(dynamic dateVal) {
      if (dateVal == null) return null;
      if (dateVal is Timestamp) return dateVal.toDate();
      if (dateVal is String) return DateTime.tryParse(dateVal);
      return null;
    }

    ProfessionCategory parseCategory(String? cat) {
      if (cat == null) return ProfessionCategory.general;
      return ProfessionCategory.values.firstWhere(
            (e) => e.name == cat,
        orElse: () => ProfessionCategory.general,
      );
    }

    return Profession(
      id: map['id'],
      name: map['name'],
      categories: List<String>.from(map['categories'] ?? []),
      isActive: map['isActive'] ?? true,
      totalIncome: (map['totalIncome'] ?? 0.0).toDouble(),
      totalExpense: (map['totalExpense'] ?? 0.0).toDouble(),
      createdAt: parseDate(map['createdAt']),
      updatedAt: parseDate(map['updatedAt']),
      description: map['description'],
      totalProduction: (map['totalProduction'] ?? 0.0).toDouble(),
      productionUnit: map['productionUnit'] ?? 'unit',
      season: map['season'] ?? '',
      targetProduction: (map['targetProduction'] ?? 0.0).toDouble(),
      budgetLimits: map['budgetLimits'] != null
          ? Map<String, double>.from(map['budgetLimits'])
          : null,
      seasonKey: map['seasonKey'] ?? '',
      benchmarkCostPerUnit: (map['benchmarkCostPerUnit'] ?? 0.0).toDouble(),
      categoryType: parseCategory(map['categoryType']),
      customMetrics: map['customMetrics'] != null
          ? Map<String, dynamic>.from(map['customMetrics'])
          : null,
      isMaster: map['isMaster'] ?? false,
      parentId: map['parentId'],
      cropType: map['cropType'] ?? '',
      areaAcres: (map['areaAcres'] ?? 0.0).toDouble(),
      rentPerAcre: (map['rentPerAcre'] ?? 0.0).toDouble(),
      productionMun: (map['productionMun'] ?? 0.0).toDouble(),
      notes: map.containsKey('notes') ? map['notes']?.toString() ?? '' : null,
      imagePaths: (map['imagePaths'] as List?)?.cast<String>() ?? const [],
      milestones: (map['milestones'] as List?)?.cast<String>() ?? const [],
      startDate: parseNullableDate(map['startDate']),
      endDate: parseNullableDate(map['endDate']),
    );
  }

  Profession copyWith({
    String? id,
    String? name,
    List<String>? categories,
    bool? isActive,
    double? totalIncome,
    double? totalExpense,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? description,
    double? totalProduction,
    String? productionUnit,
    String? season,
    double? targetProduction,
    Map<String, double>? budgetLimits,
    String? seasonKey,
    double? benchmarkCostPerUnit,
    ProfessionCategory? categoryType,
    Map<String, dynamic>? customMetrics,
    bool? isMaster,
    String? parentId,
    String? cropType,
    double? areaAcres,
    double? rentPerAcre,
    double? productionMun,
    String? notes,
    List<String>? imagePaths,
    List<String>? milestones,
    DateTime? startDate,
    DateTime? endDate,
    bool clearStartDate = false,
    bool clearEndDate = false,
  }) {
    return Profession(
      id: id ?? this.id,
      name: name ?? this.name,
      categories: categories ?? this.categories,
      isActive: isActive ?? this.isActive,
      totalIncome: totalIncome ?? this.totalIncome,
      totalExpense: totalExpense ?? this.totalExpense,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      description: description ?? this.description,
      totalProduction: totalProduction ?? this.totalProduction,
      productionUnit: productionUnit ?? this.productionUnit,
      season: season ?? this.season,
      targetProduction: targetProduction ?? this.targetProduction,
      budgetLimits: budgetLimits ?? this.budgetLimits,
      seasonKey: seasonKey ?? this.seasonKey,
      benchmarkCostPerUnit: benchmarkCostPerUnit ?? this.benchmarkCostPerUnit,
      categoryType: categoryType ?? this.categoryType,
      customMetrics: customMetrics ?? this.customMetrics,
      isMaster: isMaster ?? this.isMaster,
      parentId: parentId ?? this.parentId,
      cropType: cropType ?? this.cropType,
      areaAcres: areaAcres ?? this.areaAcres,
      rentPerAcre: rentPerAcre ?? this.rentPerAcre,
      productionMun: productionMun ?? this.productionMun,
      notes: notes ?? this.notes,
      imagePaths: imagePaths ?? this.imagePaths,
      milestones: milestones ?? this.milestones,
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
    );
  }

  // 🔥 حسابات (پرانے getters)

  double get netProfit => totalIncome - totalExpense;
  bool get isProfitable => netProfit > 0;
  double get costPerUnit =>
      totalProduction > 0 ? totalExpense / totalProduction : 0.0;
  double get profitPerUnit =>
      totalProduction > 0 ? netProfit / totalProduction : 0.0;
  double get productionProgress =>
      targetProduction > 0 ? (totalProduction / targetProduction) * 100 : 0.0;

  /// ✨ سیزن کی اصل مدت (اگر start/end موجود ہوں تو)
  int get actualDurationDays {
    final start = startDate ?? createdAt;
    final end = endDate ?? updatedAt;
    return end.difference(start).inDays;
  }

  String get displayUnit {
    switch (categoryType) {
      case ProfessionCategory.agriculture:
        return productionUnit == 'unit' ? 'کلو' : productionUnit;
      case ProfessionCategory.manufacturing:
        return productionUnit == 'unit' ? 'ٹکڑا' : productionUnit;
      case ProfessionCategory.services:
        return productionUnit == 'unit' ? 'سروس' : productionUnit;
      case ProfessionCategory.retail:
        return productionUnit == 'unit' ? 'آئٹم' : productionUnit;
      case ProfessionCategory.construction:
        return productionUnit == 'unit' ? 'پروجیکٹ' : productionUnit;
      case ProfessionCategory.education:
        return productionUnit == 'unit' ? 'طلبہ' : productionUnit;
      case ProfessionCategory.healthcare:
        return productionUnit == 'unit' ? 'مریض' : productionUnit;
      case ProfessionCategory.transportation:
        return productionUnit == 'unit' ? 'سفر' : productionUnit;
      case ProfessionCategory.technology:
        return productionUnit == 'unit' ? 'پروجیکٹ' : productionUnit;
      default:
        return productionUnit;
    }
  }

  Map<String, String> get terminology {
    switch (categoryType) {
      case ProfessionCategory.agriculture:
        return {
          'production': 'پیداوار',
          'unit': productionUnit == 'unit' ? 'کلو' : productionUnit,
          'cost_per_unit': 'فی کلو لاگت',
          'season': 'سیزن',
          'target': 'ہدف',
        };
      default:
        return {
          'production': 'پیداوار',
          'unit': productionUnit,
          'cost_per_unit': 'فی یونٹ لاگت',
          'season': 'مدت',
          'target': 'ہدف',
        };
    }
  }

  double get performanceScore {
    double score = 0.0;
    if (totalIncome > 0) {
      final profitMargin = (netProfit / totalIncome) * 100;
      if (profitMargin > 0) {
        score += (profitMargin.clamp(0, 50) / 50) * 40;
      }
    }
    if (benchmarkCostPerUnit > 0 && costPerUnit > 0) {
      final costRatio = benchmarkCostPerUnit / costPerUnit;
      score += costRatio.clamp(0, 2) * 15;
    }
    if (targetProduction > 0 && totalProduction > 0) {
      final productionRatio = totalProduction / targetProduction;
      score += productionRatio.clamp(0, 1.5) * 30;
    } else if (totalProduction > 0) {
      score += 15;
    }
    return score.clamp(0, 100);
  }

  ProfessionHealth get healthStatus {
    final score = performanceScore;
    if (score >= 80) return ProfessionHealth.excellent;
    if (score >= 60) return ProfessionHealth.good;
    if (score >= 40) return ProfessionHealth.fair;
    return ProfessionHealth.poor;
  }

  Color get healthColor {
    switch (healthStatus) {
      case ProfessionHealth.excellent:
        return Colors.green;
      case ProfessionHealth.good:
        return Colors.greenAccent;
      case ProfessionHealth.fair:
        return Colors.orange;
      case ProfessionHealth.poor:
        return Colors.red;
    }
  }

  String categoryName(AppLocalizations l10n) {
    switch (categoryType) {
      case ProfessionCategory.agriculture:
        return l10n.agriculture;
      case ProfessionCategory.manufacturing:
        return l10n.manufacturing;
      case ProfessionCategory.services:
        return l10n.services;
      case ProfessionCategory.retail:
        return l10n.retail;
      case ProfessionCategory.construction:
        return l10n.construction;
      case ProfessionCategory.education:
        return l10n.education;
      case ProfessionCategory.healthcare:
        return l10n.healthcare;
      case ProfessionCategory.transportation:
        return l10n.transportation;
      case ProfessionCategory.technology:
        return l10n.tech;
      default:
        return l10n.general;
    }
  }

  String getSeasonSummary(AppLocalizations l10n) {
    if (season.isEmpty) return '';
    return '${l10n.seasonYear}: $season\n'
        '${l10n.costPerUnit}: ${costPerUnit.toStringAsFixed(2)}\n'
        '${l10n.profit}: ${netProfit.toStringAsFixed(0)}';
  }
}

enum ProfessionHealth { excellent, good, fair, poor }