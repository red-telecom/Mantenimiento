import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/budget_item.dart';

/// Supabase implementation of BudgetService
class SupabaseBudgetService {
  final SupabaseClient _supabase = Supabase.instance.client;

  /// Recompute `committed_cost` on a leaf budget item by summing every
  /// linked purchase-order line — both `work_order_items` (Materials and
  /// Rentals) and `subcontract_items` — that point at this category, then
  /// bubble the parent totals back up.
  ///
  /// Called from the PO services (work_order_service / subcontract_service)
  /// whenever a line item is added, edited, or removed so the Budget tab
  /// stays in sync with on-the-ground commitments.
  Future<void> recomputeCommittedForBudgetItem(String budgetItemId) async {
    try {
      final wo = await _supabase
          .from('work_order_items')
          .select('quantity, unit_cost')
          .eq('budget_item_id', budgetItemId);
      final sc = await _supabase
          .from('subcontract_items')
          .select('quantity, unit_cost')
          .eq('budget_item_id', budgetItemId);

      var committed = 0.0;
      for (final r in (wo as List)) {
        final q = (r['quantity'] as num?)?.toDouble() ?? 0;
        final c = (r['unit_cost'] as num?)?.toDouble() ?? 0;
        committed += q * c;
      }
      for (final r in (sc as List)) {
        final q = (r['quantity'] as num?)?.toDouble() ?? 0;
        final c = (r['unit_cost'] as num?)?.toDouble() ?? 0;
        committed += q * c;
      }

      final leaf = await _supabase
          .from('budget_items')
          .select('parent_id, workspace_id, item_type')
          .eq('id', budgetItemId)
          .maybeSingle();
      if (leaf == null) return;

      // Guard: groups derive committed_cost from their children's rollup
      // (see _recalculateParentTotals). Writing direct PO totals onto a
      // group would clobber that rollup, so refuse non-leaf targets.
      final itemType = (leaf['item_type'] as String?) ?? 'item';
      if (itemType != 'item') {
        if (kDebugMode) {
          debugPrint(
              'recomputeCommittedForBudgetItem: skipping non-leaf $budgetItemId (item_type=$itemType)');
        }
        return;
      }

      await _supabase
          .from('budget_items')
          .update({
            'committed_cost': committed,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', budgetItemId);

      final parentId = leaf['parent_id'] as String?;
      final workspaceId = leaf['workspace_id'] as String?;
      if (parentId != null) {
        await _recalculateParentTotals(parentId, workspaceId: workspaceId);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('recomputeCommittedForBudgetItem: ERROR - $e');
      }
    }
  }

  /// Recalculate totals for a parent group by summing across its children
  Future<void> _recalculateParentTotals(
    String parentId, {
    String? workspaceId,
  }) async {
    try {
      final parentResponse = await _supabase
          .from('budget_items')
          .select()
          .eq('id', parentId)
          .maybeSingle();

      if (parentResponse == null) return;

      final parent = _toBudgetItem(parentResponse);
      final effectiveWorkspaceId = workspaceId ?? parent.workspaceId;

      final childrenSnapshot = await _supabase
          .from('budget_items')
          .select()
          .eq('workspace_id', effectiveWorkspaceId)
          .eq('parent_id', parentId);

      double totalApprovedPrice = 0;
      double totalProjectedCost = 0;
      double totalCommittedCost = 0;

      for (final row in childrenSnapshot) {
        totalApprovedPrice +=
            (row['approved_price'] as num?)?.toDouble() ?? 0.0;
        totalProjectedCost +=
            (row['projected_cost'] as num?)?.toDouble() ?? 0.0;
        totalCommittedCost +=
            (row['committed_cost'] as num?)?.toDouble() ?? 0.0;
      }

      await _supabase
          .from('budget_items')
          .update({
            'approved_price': totalApprovedPrice,
            'projected_cost': totalProjectedCost,
            'committed_cost': totalCommittedCost,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', parentId);

      if (parent.parentId != null) {
        await _recalculateParentTotals(
          parent.parentId!,
          workspaceId: effectiveWorkspaceId,
        );
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error recalculating parent totals: $e');
      }
    }
  }

  // Helper Methods

  /// Convert database row to BudgetItem directly (avoids Timestamp compatibility issues)
  BudgetItem _toBudgetItem(Map<String, dynamic> row) {
    final hierarchyLevel = (row['hierarchy_level'] as num?)?.toInt() ?? 0;
    final itemTypeStr = row['item_type'] as String?;
    final sourceTypeStr = row['source_type'] as String?;
    final upgradeStatusStr = row['upgrade_status'] as String?;

    return BudgetItem(
      id: row['id'] as String,
      workspaceId: row['workspace_id'] as String,
      projectId: row['project_id'] as String,
      parentId: row['parent_id'] as String?,
      hierarchyLevel: hierarchyLevel,
      sortOrder: (row['sort_order'] as num?)?.toInt() ?? 0,
      name: row['name'] as String,
      description: row['description'] as String?,
      categoryId: row['category_id'] as String?,
      quantity: (row['quantity'] as num?)?.toDouble() ?? 1.0,
      unit: row['unit'] as String?,
      unitCost: (row['unit_cost'] as num?)?.toDouble() ?? 0.0,
      unitPrice: (row['unit_price'] as num?)?.toDouble() ?? 0.0,
      markup: (row['markup'] as num?)?.toDouble() ?? 0.0,
      isTaxable: row['is_taxable'] as bool? ?? true,
      approvedPrice: (row['approved_price'] as num?)?.toDouble() ?? 0.0,
      approvedAt: row['approved_at'] != null
          ? DateTime.parse(row['approved_at'] as String)
          : null,
      approvedQuantity: (row['approved_quantity'] as num?)?.toDouble(),
      approvedUnitPrice: (row['approved_unit_price'] as num?)?.toDouble(),
      projectedCost: (row['projected_cost'] as num?)?.toDouble() ?? 0.0,
      committedCost: (row['committed_cost'] as num?)?.toDouble() ?? 0.0,
      finalCost: (row['final_cost'] as num?)?.toDouble() ?? 0.0,
      isComplete: row['is_complete'] as bool? ?? false,
      completedDate: row['completed_date'] != null
          ? DateTime.parse(row['completed_date'] as String)
          : null,
      itemType: itemTypeStr != null
          ? BudgetItemType.values.firstWhere(
              (e) => e.name == itemTypeStr,
              orElse: () => hierarchyLevel < 2
                  ? BudgetItemType.group
                  : BudgetItemType.item,
            )
          : (hierarchyLevel < 2 ? BudgetItemType.group : BudgetItemType.item),
      createdAt: row['created_at'] != null
          ? DateTime.parse(row['created_at'] as String)
          : DateTime.now(),
      updatedAt: row['updated_at'] != null
          ? DateTime.parse(row['updated_at'] as String)
          : DateTime.now(),
      notes: row['notes'] as String?,
      // New fields for Change Orders/Upgrades/Holdback
      sourceType: sourceTypeStr != null
          ? BudgetItemSource.values.firstWhere(
              (e) => e.name == _snakeToCamel(sourceTypeStr),
              orElse: () => BudgetItemSource.base,
            )
          : BudgetItemSource.base,
      changeOrderId: row['change_order_id'] as String?,
      upgradeStatus: upgradeStatusStr != null
          ? UpgradeStatus.values.firstWhere(
              (e) => e.name == upgradeStatusStr,
              orElse: () => UpgradeStatus.offered,
            )
          : null,
      costType: BudgetCostType.fromString(row['cost_type'] as String?),
      holdbackPercent: (row['holdback_percent'] as num?)?.toDouble(),
      holdbackReleased: row['holdback_released'] as bool? ?? false,
      holdbackReleasedDate: row['holdback_released_date'] != null
          ? DateTime.parse(row['holdback_released_date'] as String)
          : null,
      isAllowance: row['is_allowance'] as bool? ?? false,
    );
  }

  /// Convert snake_case to camelCase for enum parsing
  String _snakeToCamel(String input) {
    final parts = input.split('_');
    if (parts.length == 1) return input;
    return parts[0] +
        parts
            .skip(1)
            .map(
              (p) => p.isEmpty ? '' : '${p[0].toUpperCase()}${p.substring(1)}',
            )
            .join();
  }
}
