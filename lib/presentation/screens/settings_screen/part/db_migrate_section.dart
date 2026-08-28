import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../../core/l10n/app_localizations.dart';
import '../../../../data/migration/isar_to_postgres.dart';

/// Isar → PostgreSQL göçürme bölümi
class DbMigrateSection extends StatefulWidget {
  const DbMigrateSection({super.key});

  @override
  State<DbMigrateSection> createState() => _DbMigrateSectionState();
}

class _DbMigrateSectionState extends State<DbMigrateSection> {
  bool _migrating = false;
  String? _result;
  bool _isError = false;

  Future<void> _migrate() async {
    final s = S.of(context);
    setState(() {
      _migrating = true;
      _result = null;
    });

    final res = await migrateIsarToPostgres();
    if (!mounted) return;

    setState(() {
      _migrating = false;
      _isError = !res.isOk;
      _result = res.isOk
          ? '${s.dbMigrateDone(res.total)}\n'
                '${res.moved.entries.map((e) => '${e.key}: ${e.value}').join(', ')}'
          : res.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = S.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.dbMigrateHint, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _migrating ? null : _migrate,
              icon: _migrating
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(CupertinoIcons.arrow_right_arrow_left),
              label: Text(s.dbMigrate),
            ),
          ),
          if (_result != null) ...[
            const SizedBox(height: 12),
            Text(
              _result!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: _isError ? scheme.error : Colors.green,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
