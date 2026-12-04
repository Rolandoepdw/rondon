import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/widgets/app_badge.dart';
import 'package:rondon/core/widgets/app_button.dart';
import 'package:rondon/core/widgets/app_empty_state.dart';
import 'package:rondon/core/widgets/app_shift_card.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';
import 'package:rondon/features/shifts/presentation/cubit/shift_templates_cubit.dart';
import 'package:rondon/features/shifts/presentation/pages/shift_template_form_page.dart';

class ShiftTemplatesPage extends StatefulWidget {
  const ShiftTemplatesPage({super.key});

  @override
  State<ShiftTemplatesPage> createState() => _ShiftTemplatesPageState();
}

class _ShiftTemplatesPageState extends State<ShiftTemplatesPage> {
  @override
  void initState() {
    super.initState();
    context.read<ShiftTemplatesCubit>().loadShiftTemplates();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ShiftTemplatesCubit, ShiftTemplatesState>(
      builder: (context, state) {
        if (state is ShiftTemplatesLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (state is ShiftTemplatesError) {
          return AppEmptyState(
            icon: Icons.error_outline,
            title: 'No se pudieron cargar las plantillas',
            description: state.message,
            action: AppButton.primary(
              label: 'Reintentar',
              onPressed: () =>
                  context.read<ShiftTemplatesCubit>().loadShiftTemplates(),
            ),
          );
        }

        if (state is ShiftTemplatesLoaded) {
          final templates = state.templates;
          final isEmpty = templates.isEmpty;

          return Scaffold(
            backgroundColor: Colors.transparent,
            body: isEmpty
                ? AppEmptyState(
                    icon: Icons.alarm_off_outlined,
                    title: 'Aún no hay plantillas',
                    description: 'Define los horarios de las guardias para que el motor pueda planificar.',
                    action: AppButton.primary(
                      label: 'Crear plantilla',
                      icon: Icons.add_alarm,
                      onPressed: () => _openForm(context),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppSizes.lg,
                      AppSizes.sm,
                      AppSizes.lg,
                      AppSizes.xxl,
                    ),
                    itemCount: templates.length + 1,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSizes.sm),
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSizes.xs),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${templates.length} turno${templates.length == 1 ? '' : 's'} disponible${templates.length == 1 ? '' : 's'}',
                                  style: context.textTheme.bodySmall,
                                ),
                              ),
                              AppButton.tertiary(
                                label: 'Nueva plantilla',
                                icon: Icons.add,
                                onPressed: () => _openForm(context),
                              ),
                            ],
                          ),
                        );
                      }
                      return _TemplateCard(template: templates[index - 1]);
                    },
                  ),
            floatingActionButton: isEmpty
                ? null
                : FloatingActionButton(
                    onPressed: () => _openForm(context),
                    tooltip: 'Crear plantilla',
                    child: const Icon(Icons.add_alarm),
                  ),
          );
        }

        return const SizedBox.shrink();
      },
    );
  }

  void _openForm(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ShiftTemplateFormPage()),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  final ShiftTemplateEntity template;

  const _TemplateCard({required this.template});

  @override
  Widget build(BuildContext context) {
    return AppShiftCard(
      title: template.name,
      timeRange: '${template.startTime} – ${template.endTime}',
      detailIcon: Icons.tune,
      details: [
        '${template.targetQuota} personas',
        '${template.minActiveProfiles} activo${template.minActiveProfiles == 1 ? '' : 's'} mínimo',
        template.allowedGender.displayName,
      ],
      badges: [
        AppBadge(
          label: template.isActive ? 'Activa' : 'Inactiva',
          type: template.isActive ? AppBadgeType.success : AppBadgeType.error,
        ),
      ],
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.edit_outlined, size: 19),
            tooltip: 'Editar plantilla',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ShiftTemplateFormPage(template: template),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.delete_outline,
              size: 19,
              color: AppColors.error,
            ),
            tooltip: 'Desactivar plantilla',
            onPressed: () => _confirmDelete(context),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context) {
    context.showThemedDialog(
      title: const Text('Desactivar plantilla'),
      content: Text(
        'La plantilla "${template.name}" dejará de usarse en nuevas planificaciones. '
        'Los turnos ya generados se conservan.',
      ),
      actions: [
        AppButton.tertiary(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(context),
        ),
        AppButton.danger(
          label: 'Desactivar',
          onPressed: () {
            context.read<ShiftTemplatesCubit>().removeShiftTemplate(
              template.id,
            );
            Navigator.pop(context);
          },
        ),
      ],
    );
  }
}
