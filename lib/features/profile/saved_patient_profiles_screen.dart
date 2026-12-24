import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/atmospheric_background.dart';
import '../../core/widgets/circle_action_button.dart';
import '../prescriptions/prescription_vault.dart';
import 'models/patient_profile.dart';
import 'providers/patient_profiles_provider.dart';
import 'providers/profile_notifier.dart';
import 'widgets/add_edit_patient_sheet.dart';
import 'widgets/patient_profile_card.dart';

class SavedPatientProfilesScreen extends StatelessWidget {
  const SavedPatientProfilesScreen({
    super.key,
    required this.userName,
  });
  final String userName;

  @override
  Widget build(BuildContext context) => _ProfilesView(
    userName: userName,
  );
}

class _ProfilesView extends StatelessWidget {
  const _ProfilesView({required this.userName});
  final String userName;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTheme.background,
    body: Column(
      children: [
        const PharmaSubpageHeader(
          title: 'Saved Patient Profiles',
          subtitle: 'Prescriptions for your family',
        ),
        Expanded(
          child: Consumer<PatientProfilesProvider>(
            builder: (context, state, _) {
              if (state.loading) return const _LoadingProfiles();
              if (state.error != null) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Could not load patient profiles. Check your connection and try again.'),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: state.refresh,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                );
              }
              final profiles = [...state.profiles]
                ..sort((a, b) {
                  if (a.isSelf != b.isSelf) return a.isSelf ? -1 : 1;
                  return b.lastUpdated.compareTo(a.lastUpdated);
                });
              return AppTheme.constrainWidth(
                RefreshIndicator(
                  onRefresh: state.refresh,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      AppTheme.horizontalPadding(context),
                      8,
                      AppTheme.horizontalPadding(context),
                      24,
                    ),
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(bottom: 14),
                        child: Text(
                          'Choose a patient to view their prescription vault.',
                          style: TextStyle(fontSize: 13.5, color: AppTheme.mutedText),
                        ),
                      ),
              ...profiles.asMap().entries.map((entry) {
                final profile = entry.value;
                return TweenAnimationBuilder<double>(
                  key: ValueKey(profile.id),
                  tween: Tween(begin: 0, end: 1),
                  duration: Duration(milliseconds: 180 + entry.key * 45),
                  builder: (context, value, child) => Opacity(
                    opacity: value,
                    child: Transform.translate(
                      offset: Offset(0, 8 * (1 - value)),
                      child: child,
                    ),
                  ),
                  child: PatientProfileCard(
                    profile: profile,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => PrescriptionVault(
                          patientName: profile.name,
                          patientId: profile.id,
                          allergies: profile.allergies,
                        ),
                      ),
                    ),
                    onEdit: () => _edit(context, profile),
                    onDefault: () => state.setDefault(profile),
                    onDelete: () => _delete(context, profile),
                  ),
                );
              }),
              if (profiles.length <= 1) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceLow,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.outlineBorder),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline, color: AppTheme.primary, size: 24),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Add family members to manage and upload their prescriptions separately.',
                          style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
                ),
        );
      },
    ),
        ),
      ],
    ),
    bottomNavigationBar: PharmaFloatingBottomBar(
      child: Consumer<PatientProfilesProvider>(
        builder: (context, state, _) => ElevatedButton.icon(
          onPressed: () => _edit(context),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(double.infinity, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
            ),
          ),
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('Add family member'),
        ),
      ),
    ),
  );

  Future<void> _edit(BuildContext context, [PatientProfile? current]) async {
    final value = await showAddEditPatientSheet(context, profile: current);
    if (value == null || !context.mounted) return;
    final state = context.read<PatientProfilesProvider>();
    final duplicate = state.profiles.any(
      (p) =>
          p.id != value.id &&
          p.name.toLowerCase() == value.name.toLowerCase() &&
          p.relation == value.relation,
    );
    if (duplicate) {
      AppToast.error(context, 'A profile with this name and relation already exists.');
      return;
    }
    final occupiedRelation = state.profiles.any(
      (p) =>
          p.id != value.id &&
          p.relation == value.relation &&
          (value.relation == PatientRelation.father ||
              value.relation == PatientRelation.mother),
    );
    if (occupiedRelation) {
      AppToast.error(context, 'Only one ${value.relation.label} profile can be saved.');
      return;
    }
    await state.save(value, add: current == null);
    if (value.isSelf && context.mounted) {
      try {
        context.read<ProfileNotifier>().setName(value.name);
      } catch (_) {}
    }
  }

  Future<void> _delete(BuildContext context, PatientProfile profile) async {
    if (profile.isSelf) return;
    final confirmed = await showPharmaConfirmSheet(
      context,
      title: 'Delete ${profile.name}?',
      message:
          'This will remove ${profile.name} and their saved prescriptions. This action cannot be undone.',
      confirmLabel: 'Delete',
      icon: Icons.delete_outline_rounded,
      destructive: true,
    );
    if (confirmed && context.mounted) {
      await context.read<PatientProfilesProvider>().delete(profile.id);
    }
  }
}

class _LoadingProfiles extends StatelessWidget {
  const _LoadingProfiles();
  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(48),
      child: CircularProgressIndicator(color: AppTheme.primary),
    ),
  );
}
