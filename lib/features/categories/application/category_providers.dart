import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/categories/data/drift_category_repository.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Category storage.
final categoryRepositoryProvider = Provider<CategoryRepository>(
  (ref) => DriftCategoryRepository(ref.watch(appDatabaseProvider)),
);

/// Active categories of one kind, for pickers.
final categoriesProvider = StreamProvider.family<List<Category>, CategoryKind>(
  (ref, kind) => ref.watch(categoryRepositoryProvider).watchCategories(kind),
);

/// All categories of one kind including archived, for management.
final allCategoriesProvider =
    StreamProvider.family<List<Category>, CategoryKind>(
      (ref, kind) => ref
          .watch(categoryRepositoryProvider)
          .watchCategories(kind, includeArchived: true),
    );

/// Most-used active categories of one kind over the last 90 days.
final topCategoriesProvider =
    StreamProvider.family<List<Category>, CategoryKind>((ref, kind) {
      final since = LocalDate.addDays(ref.watch(todayProvider), -90);
      return ref
          .watch(categoryRepositoryProvider)
          .watchTopCategories(kind, since: since);
    });
