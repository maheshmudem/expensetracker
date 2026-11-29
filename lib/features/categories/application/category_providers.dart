import 'package:expensetracker/core/providers.dart';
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
