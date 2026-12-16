import 'package:flutter/material.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/app_theme.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/widgets/app_button.dart';
import 'package:rondon/core/widgets/app_card.dart';

typedef PreserveRawDatabaseCallback = Future<String> Function();
typedef RetryStartupCallback = Future<String?> Function();

class MigrationRecoveryApp extends StatelessWidget {
  final String message;
  final PreserveRawDatabaseCallback onPreserveCopy;
  final RetryStartupCallback onRetry;

  const MigrationRecoveryApp({
    super.key,
    required this.message,
    required this.onPreserveCopy,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rondón',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: MigrationRecoveryPage(
        message: message,
        onPreserveCopy: onPreserveCopy,
        onRetry: onRetry,
      ),
    );
  }
}

class MigrationRecoveryPage extends StatefulWidget {
  final String message;
  final PreserveRawDatabaseCallback onPreserveCopy;
  final RetryStartupCallback onRetry;

  const MigrationRecoveryPage({
    super.key,
    required this.message,
    required this.onPreserveCopy,
    required this.onRetry,
  });

  @override
  State<MigrationRecoveryPage> createState() => _MigrationRecoveryPageState();
}

class _MigrationRecoveryPageState extends State<MigrationRecoveryPage> {
  bool _copying = false;
  bool _retrying = false;
  String? _copiedPath;
  String? _error;
  String? _status;

  Future<void> _preserveCopy() async {
    if (_copying || _retrying) return;
    setState(() {
      _copying = true;
      _error = null;
      _status = null;
    });
    try {
      final path = await widget.onPreserveCopy();
      if (!mounted) return;
      setState(() {
        _copiedPath = path;
        _status =
            'Copia guardada. Puedes conservarla antes de reparar la base.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo guardar la copia: $error');
    } finally {
      if (mounted) setState(() => _copying = false);
    }
  }

  Future<void> _retry() async {
    if (_copying || _retrying) return;
    setState(() {
      _retrying = true;
      _error = null;
      _status = null;
    });
    try {
      final error = await widget.onRetry();
      if (!mounted) return;
      if (error == null) {
        setState(() => _status = 'La base ya se puede abrir. Reiniciando...');
      } else {
        setState(() => _error = error);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo reintentar la actualización: $error');
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSizes.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: AppCard(
                padding: const EdgeInsets.all(AppSizes.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.error,
                      size: 36,
                    ),
                    const SizedBox(height: AppSizes.md),
                    Text(
                      'No se pudo actualizar la base de datos',
                      style: context.textTheme.titleLarge,
                    ),
                    const SizedBox(height: AppSizes.sm),
                    Text(widget.message, style: context.textTheme.bodyMedium),
                    const SizedBox(height: AppSizes.md),
                    Text(
                      'La actualización se canceló y tus datos originales '
                      'siguen intactos. Guarda una copia del archivo para '
                      'revisarlo o vuelve a intentar cuando resuelvas el '
                      'conflicto.',
                      style: context.textTheme.bodySmall,
                    ),
                    if (_status != null) ...[
                      const SizedBox(height: AppSizes.md),
                      Text(
                        _status!,
                        style: context.textTheme.bodyMedium?.copyWith(
                          color: AppColors.success,
                        ),
                      ),
                    ],
                    if (_copiedPath != null) ...[
                      const SizedBox(height: AppSizes.xs),
                      SelectableText(
                        _copiedPath!,
                        style: context.textTheme.bodySmall,
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: AppSizes.md),
                      Text(
                        _error!,
                        style: context.textTheme.bodyMedium?.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSizes.lg),
                    Wrap(
                      spacing: AppSizes.sm,
                      runSpacing: AppSizes.sm,
                      children: [
                        AppButton.primary(
                          label: 'Guardar copia de la base',
                          icon: Icons.save_alt,
                          isLoading: _copying,
                          onPressed: _copying || _retrying
                              ? null
                              : _preserveCopy,
                        ),
                        AppButton.secondary(
                          label: 'Reintentar',
                          icon: Icons.refresh,
                          isLoading: _retrying,
                          onPressed: _copying || _retrying ? null : _retry,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSizes.md),
                    Text(
                      'La copia se guarda en la carpeta recovery junto a la '
                      'base de datos.',
                      style: context.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
