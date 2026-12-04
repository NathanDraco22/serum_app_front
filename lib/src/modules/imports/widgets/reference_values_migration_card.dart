import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../cubits/imports_cubit/imports_cubit.dart';

typedef ReferenceValuesFilePicker =
    Future<({String name, Uint8List bytes})?> Function();

class _ParsedReferenceValuesPreview {
  final String fileName;
  final List<Map<String, dynamic>> tests;
  final int totalRanges;

  const _ParsedReferenceValuesPreview({
    required this.fileName,
    required this.tests,
    required this.totalRanges,
  });
}

/// Tarjeta para migrar únicamente los `referenceValues` de pruebas existentes
/// desde un archivo JSON (por ejemplo, `reference_values_migration.json`).
class ReferenceValuesMigrationCard extends StatefulWidget {
  final bool isLoading;
  final ReferenceValuesFilePicker? onPickFile;

  const ReferenceValuesMigrationCard({
    super.key,
    required this.isLoading,
    this.onPickFile,
  });

  @override
  State<ReferenceValuesMigrationCard> createState() =>
      _ReferenceValuesMigrationCardState();
}

class _ReferenceValuesMigrationCardState
    extends State<ReferenceValuesMigrationCard> {
  _ParsedReferenceValuesPreview? _preview;
  String? _validationError;

  Future<void> _pickAndParseJson() async {
    try {
      final picked = widget.onPickFile != null
          ? await widget.onPickFile!()
          : await _defaultPickFile();

      if (picked == null) return;

      final preview = _parseAndValidate(picked.name, picked.bytes);
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _validationError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _preview = null;
        _validationError = e.toString().replaceFirst('FormatException: ', '');
      });
    }
  }

  Future<({String name, Uint8List bytes})?> _defaultPickFile() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    return (name: file.name, bytes: bytes);
  }

  _ParsedReferenceValuesPreview _parseAndValidate(
    String fileName,
    Uint8List bytes,
  ) {
    var content = utf8.decode(bytes);
    if (content.startsWith('\uFEFF')) {
      content = content.substring(1);
    }

    final decoded = jsonDecode(content);
    final List<dynamic> rawTests;
    if (decoded is Map<String, dynamic> && decoded['tests'] is List) {
      rawTests = decoded['tests'] as List<dynamic>;
    } else if (decoded is List) {
      rawTests = decoded;
    } else {
      throw const FormatException(
        'El JSON debe contener {"tests": [...]} o un arreglo de pruebas con "code" y "referenceValues".',
      );
    }

    if (rawTests.isEmpty) {
      throw const FormatException(
        'La lista de pruebas a migrar no puede estar vacía.',
      );
    }

    final parsedTests = <Map<String, dynamic>>[];
    var totalRanges = 0;

    for (final item in rawTests) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException(
          'Cada elemento de "tests" debe ser un objeto JSON válido.',
        );
      }
      final code = (item['code'] as String?)?.trim() ?? '';
      final refs = item['referenceValues'];
      if (code.isEmpty || refs is! List) {
        throw const FormatException(
          'Cada prueba debe incluir un "code" no vacío y una lista "referenceValues".',
        );
      }
      totalRanges += refs.length;
      parsedTests.add({'code': code, 'referenceValues': refs});
    }

    return _ParsedReferenceValuesPreview(
      fileName: fileName,
      tests: parsedTests,
      totalRanges: totalRanges,
    );
  }

  void _confirmAndMigrate() {
    final preview = _preview;
    if (preview == null) return;
    final cubit = context.read<ImportsCubit>();

    showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final theme = Theme.of(dialogCtx);
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.tune_rounded, color: theme.colorScheme.primary),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Confirmar Migración de Rangos'),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Se actualizarán los rangos de referencia de ${preview.tests.length} pruebas (${preview.totalRanges} rangos) desde "${preview.fileName}".',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.indigo.withAlpha(20),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.indigo.withAlpha(70)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        color: Colors.indigo,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Migración controlada: solo reemplaza "referenceValues" en pruebas existentes por código. No modifica precios, nombres ni crea pruebas nuevas.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.indigo.shade900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.cloud_upload_rounded, size: 18),
              label: const Text('Migrar Rangos'),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
            ),
          ],
        );
      },
    ).then((confirmed) {
      if (confirmed == true && mounted) {
        cubit.migrateReferenceValues(
          tests: preview.tests,
          fileName: preview.fileName,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = _preview;

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: theme.colorScheme.outlineVariant.withAlpha(140)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.indigo.withAlpha(30),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.tune_rounded,
                    color: Colors.indigo.shade700,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Migrar Valores de Referencia (Archivo JSON)',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Sube un archivo .json de migración (por ejemplo, reference_values_migration.json) para actualizar únicamente los rangos de referencia (useGender, useAge, límites) por código de prueba, sin alterar precios ni nombres.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (_validationError != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer.withAlpha(120),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: theme.colorScheme.error.withAlpha(100),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _validationError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (preview != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.indigo.withAlpha(18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.indigo.withAlpha(80)),
                ),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.description_outlined,
                          color: Colors.indigo.shade700,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          preview.fileName,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    Chip(
                      label: Text('${preview.tests.length} pruebas'),
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      label: Text('${preview.totalRanges} rangos'),
                      visualDensity: VisualDensity.compact,
                    ),
                    TextButton.icon(
                      onPressed: widget.isLoading
                          ? null
                          : () => setState(() => _preview = null),
                      icon: const Icon(Icons.close_rounded, size: 16),
                      label: const Text('Quitar'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                OutlinedButton.icon(
                  onPressed: widget.isLoading ? null : _pickAndParseJson,
                  icon: const Icon(Icons.folder_open_rounded, size: 18),
                  label: Text(
                    preview == null
                        ? 'Seleccionar archivo .json'
                        : 'Cambiar archivo .json',
                  ),
                ),
                FilledButton.icon(
                  onPressed: (widget.isLoading || preview == null)
                      ? null
                      : _confirmAndMigrate,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Migrar Valores de Referencia'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
