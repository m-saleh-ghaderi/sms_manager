import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';

/// Top search bar widget for the home screen.
///
/// Encapsulates the Material 3 search bar look-and-feel with RTL/LTR support.
class HomeSearchBar extends StatelessWidget {
  const HomeSearchBar({
    super.key,
    this.onTap,
  });

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: SearchBar(
        hintText: l10n.homeSearchHint,
        leading: const Icon(Icons.search),
        trailing: [
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: l10n.filtersTooltip,
            onPressed: () {
              // Filters placeholder for upcoming phases
            },
          ),
        ],
        onTap: onTap,
      ),
    );
  }
}
