import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';

Future<void> showGenerateRangeDialog(BuildContext context) async {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final range = await showDateRangePicker(
    context: context,
    firstDate: DateTime(today.year, today.month, today.day - 30),
    lastDate: DateTime(today.year, today.month, today.day + 365),
    initialDateRange: DateTimeRange(
      start: today,
      end: DateTime(today.year, today.month, today.day + 30),
    ),
    helpText: 'Planificar guardias',
    saveText: 'Generar',
    builder: (context, child) {
      return Theme(
        data: context.theme.copyWith(
          datePickerTheme: DatePickerThemeData(
            backgroundColor: AppColors.surfaceContainerHigh,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSizes.radiusLg),
              side: const BorderSide(color: AppColors.outlineSoft),
            ),
            rangeSelectionBackgroundColor: AppColors.primarySoft,
            headerBackgroundColor: AppColors.surfaceContainerLow,
            headerForegroundColor: AppColors.onSurface,
          ),
        ),
        child: child!,
      );
    },
  );

  if (range == null || !context.mounted) return;
  await context.read<ShiftsCubit>().generateShiftsRange(range.start, range.end);
}
