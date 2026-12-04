import 'package:material_ui/material_ui.dart';
import 'package:serum_business/serum_business.dart';

class DoctorsWithoutOrdersView extends StatelessWidget {
  final DoctorsWithoutOrdersReportResponse report;

  const DoctorsWithoutOrdersView({super.key, required this.report});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final doctors = report.summary.doctors;

    if (doctors.isEmpty) {
      return Center(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withAlpha(80),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.check_circle_outline,
                size: 48,
                color: theme.colorScheme.outline,
              ),
              const SizedBox(height: 12),
              Text(
                'Todos los médicos registrados enviaron órdenes en este rango.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withAlpha(80),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Row(
              children: [
                Icon(Icons.person_off_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Médicos sin Órdenes (${doctors.length})',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.separated(
              itemCount: doctors.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                color: theme.colorScheme.outlineVariant.withAlpha(80),
              ),
              itemBuilder: (context, index) {
                final doctor = doctors[index];
                return ListTile(
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: theme.colorScheme.surfaceContainerHigh,
                    child: Text(
                      '${index + 1}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Text(
                    doctor.doctorName,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    doctor.specialty.isNotEmpty ? doctor.specialty : 'General',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showDoctorInfoDialog(context, doctor),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showDoctorInfoDialog(BuildContext context, InactiveDoctorItem doctor) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.medical_information_outlined, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                doctor.doctorName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DoctorInfoRow(
                icon: Icons.work_outline_rounded,
                label: 'Especialidad',
                value: doctor.specialty.isNotEmpty
                    ? doctor.specialty
                    : 'General',
              ),
              _DoctorInfoRow(
                icon: Icons.phone_outlined,
                label: 'Teléfono',
                value: (doctor.phone != null && doctor.phone!.isNotEmpty)
                    ? doctor.phone!
                    : 'No registrado',
              ),
              _DoctorInfoRow(
                icon: Icons.email_outlined,
                label: 'Correo',
                value: (doctor.email != null && doctor.email!.isNotEmpty)
                    ? doctor.email!
                    : 'No registrado',
              ),
              _DoctorInfoRow(
                icon: Icons.badge_outlined,
                label: 'Cédula / Registro',
                value: (doctor.cardId != null && doctor.cardId!.isNotEmpty)
                    ? doctor.cardId!
                    : 'No registrado',
              ),
              _DoctorInfoRow(
                icon: Icons.store_outlined,
                label: 'Sucursal de origen',
                value: doctor.originBranchName.isNotEmpty
                    ? doctor.originBranchName
                    : doctor.originBranch,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }
}

class _DoctorInfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _DoctorInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
