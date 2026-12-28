import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bloompath/core/constants/app_colors.dart';
import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/features/explore/ai_generating_screen.dart';
import 'package:bloompath/features/onboarding/onboarding_steps.dart';
import 'package:bloompath/providers/user_provider.dart';

/// Quick starter prompts covering common everyday wellness goals.
const List<String> kStarterGoalPrompts = <String>[
  'Fix 3 am insomnia & sleep schedule',
  'Clear acne & oily skin routine',
  'Beginner home bodyweight workout',
  'Deep study focus for exams',
  'Desk neck & posture relief',
];

/// Minimum trimmed character length for a custom pathway prompt.
const int kMinPromptLength = 10;

/// Maximum trimmed character length for a custom pathway prompt.
const int kMaxPromptLength = 300;

/// Natural-language goal input screen launched from the Explore screen's
/// "Create Custom AI Pathway" banner.
class CreatePathwayScreen extends ConsumerStatefulWidget {
  const CreatePathwayScreen({super.key});

  @override
  ConsumerState<CreatePathwayScreen> createState() =>
      _CreatePathwayScreenState();
}

class _CreatePathwayScreenState extends ConsumerState<CreatePathwayScreen> {
  final TextEditingController _promptController = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late String _experienceLevel;
  late int _dailyAvailableMinutes;
  late String _environment;
  bool _hasPrefilledFromProfile = false;
  bool _showValidationErrors = false;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(userProfileProvider);
    _experienceLevel = _resolveExperienceLevel(profile?.experienceLevel);
    _dailyAvailableMinutes = _resolveDailyMinutes(
      profile?.dailyAvailableMinutes,
    );
    _environment = _resolveEnvironment(profile?.environment);
    _hasPrefilledFromProfile = profile != null;
  }

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  String _resolveExperienceLevel(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final choice in kExperienceLevels) {
      if (choice.value == normalized) return choice.value;
    }
    return kExperienceLevels.first.value;
  }

  int _resolveDailyMinutes(int? raw) {
    if (raw == null || raw <= 0) return 20;
    var best = kDailyTimeBudgets.first.value;
    var bestDiff = (raw - best).abs();
    for (final choice in kDailyTimeBudgets) {
      final diff = (raw - choice.value).abs();
      if (diff < bestDiff) {
        best = choice.value;
        bestDiff = diff;
      }
    }
    return best;
  }

  String _resolveEnvironment(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final choice in kEnvironmentOptions) {
      if (choice.value == normalized) return choice.value;
    }
    return kEnvironmentOptions.first.value;
  }

  String? _validatePrompt(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.length < kMinPromptLength) {
      return 'Describe your goal in at least $kMinPromptLength characters.';
    }
    if (trimmed.length > kMaxPromptLength) {
      return 'Keep your goal under $kMaxPromptLength characters.';
    }
    return null;
  }

  void _selectStarterPrompt(String starter) {
    _promptController.text = starter;
    _promptController.selection = TextSelection.collapsed(
      offset: starter.length,
    );
    if (_showValidationErrors) {
      _formKey.currentState?.validate();
    }
    setState(() {});
  }

  void _submit() {
    setState(() {
      _showValidationErrors = true;
    });
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final prompt = _promptController.text.trim();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AiGeneratingScreen(
          prompt: prompt,
          experienceLevel: _experienceLevel,
          dailyAvailableMinutes: _dailyAvailableMinutes,
          environment: _environment,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;
    final trimmedLength = _promptController.text.trim().length;
    final isOverLimit = trimmedLength > kMaxPromptLength;

    return Scaffold(
      appBar: AppBar(title: const Text('Create Custom Pathway')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          autovalidateMode: _showValidationErrors
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'What wellness habit would you like to build?',
                  style: textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Describe your goal in plain language. We will tailor a calm, '
                  'step-by-step routine around your schedule.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  key: const Key('custom_goal_prompt_field'),
                  controller: _promptController,
                  minLines: 3,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  validator: _validatePrompt,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText:
                        'e.g., Help me sleep before midnight and feel fresher at 7 am',
                    alignLabelWithHint: true,
                    suffixIcon: _promptController.text.isNotEmpty
                        ? IconButton(
                            key: const Key('clear_prompt_button'),
                            tooltip: 'Clear prompt',
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: () {
                              _promptController.clear();
                              setState(() {});
                            },
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$kMinPromptLength–$kMaxPromptLength characters',
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      '$trimmedLength / $kMaxPromptLength',
                      key: const Key('prompt_char_counter'),
                      style: textTheme.labelSmall?.copyWith(
                        color: isOverLimit
                            ? colorScheme.error
                            : colorScheme.onSurfaceVariant,
                        fontWeight: isOverLimit
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Starter ideas',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: kStarterGoalPrompts.map((starter) {
                    return ActionChip(
                      avatar: Icon(
                        Icons.auto_awesome_outlined,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      label: Text(starter),
                      onPressed: () => _selectStarterPrompt(starter),
                    );
                  }).toList(),
                ),
                const SizedBox(height: AppSpacing.lg),
                Container(
                  padding: AppSpacing.cardPadding,
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Preferences',
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (_hasPrefilledFromProfile) ...[
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'From profile',
                                textAlign: TextAlign.end,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelSmall?.copyWith(
                                  color: colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm + 4),
                      Text(
                        'Experience level',
                        style: textTheme.labelMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs + 2),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        children: kExperienceLevels.map((choice) {
                          return ChoiceChip(
                            key: Key('override_experience_${choice.value}'),
                            label: Text(choice.label),
                            selected: _experienceLevel == choice.value,
                            onSelected: (_) {
                              setState(() => _experienceLevel = choice.value);
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Daily available time',
                        style: textTheme.labelMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs + 2),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        children: kDailyTimeBudgets.map((choice) {
                          return ChoiceChip(
                            key: Key('override_minutes_${choice.value}'),
                            label: Text(choice.label),
                            selected: _dailyAvailableMinutes == choice.value,
                            onSelected: (_) {
                              setState(
                                () => _dailyAvailableMinutes = choice.value,
                              );
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Environment',
                        style: textTheme.labelMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs + 2),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        children: kEnvironmentOptions.map((choice) {
                          return ChoiceChip(
                            key: Key('override_environment_${choice.value}'),
                            label: Text(choice.label),
                            selected: _environment == choice.value,
                            onSelected: (_) {
                              setState(() => _environment = choice.value);
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Container(
                  key: const Key('wellness_disclaimer_banner'),
                  padding: AppSpacing.cardPadding,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.warningContainerDark
                        : AppColors.warningContainerLight,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(
                      color:
                          (isDark ? AppColors.warningDark : AppColors.warning)
                              .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 20,
                        color: isDark
                            ? AppColors.warningDark
                            : AppColors.warning,
                      ),
                      const SizedBox(width: AppSpacing.sm + 2),
                      Expanded(
                        child: Text(
                          'Wellness guidance only: BloomPath builds everyday '
                          'habit routines and does not provide medical '
                          'diagnosis, prescriptions, or clinical treatment.',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurface,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            border: Border(top: BorderSide(color: colorScheme.outlineVariant)),
          ),
          child: FilledButton.icon(
            key: const Key('generate_pathway_button'),
            onPressed: _submit,
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Generate Pathway'),
          ),
        ),
      ),
    );
  }
}
