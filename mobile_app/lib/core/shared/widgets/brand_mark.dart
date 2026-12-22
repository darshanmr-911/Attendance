import 'package:material_ui/material_ui.dart';

import '../../constants/app_constants.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 52,
          width: 52,
          decoration: BoxDecoration(
            color: colors.primary,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(Icons.fact_check_outlined, color: colors.onPrimary),
        ),
        const SizedBox(width: 14),
        Text(
          AppConstants.applicationName,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(color: colors.primary, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}
