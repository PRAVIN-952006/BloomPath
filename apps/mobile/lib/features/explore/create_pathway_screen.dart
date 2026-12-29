import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bloompath/core/constants/app_colors.dart';
import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/features/explore/ai_generating_screen.dart';
import 'package:bloompath/features/onboarding/onboarding_steps.dart';
import 'package:bloompath/models/user_profile.dart';
import 'package:bloompath/providers/user_provider.dart';

/// Request parameters passed from [CreatePathwayScreen] to [AiGeneratingScreen].
@immutable
class PathwayGenerationRequest {
  const PathwayGenerationRequest({
    required this.prompt,
    required this.experienceLevel,
    required this.dailyAvailableMinutes,
    required this.environment,
    this.durationWeeks = 2,
    this.preferReviewedFallback = false,
  });

  final String prompt;
  final String experienceLevel;
  final int dailyAvailableMinutes;
  final String environment;
  final int durationWeeks;
  final bool preferReviewedFallback;
}

class _StarterGoal {
  const _StarterGoal({
    required this.label,
    required this.prompt,
    required this.icon,
  });

  final String label;
  final String prompt;
  final IconData icon;
}

const List<_StarterGoal> _starterGoals = <_StarterGoal>[
  _StarterGoal(
    label: 'Fix 3 am sleep',
    prompt: 'Fix my 3 am insomnia and build a steady sleep routine',
    icon: Icons.bedtime_outlined,
  ),
  _StarterGoal(
    label: 'Desk neck relief',
    prompt: 'Ease stiff neck and lower back pain from sitting at a desk',
    icon: Icons.chair_alt_outlined,
  ),
  _StarterGoal(
    label: 'Beginner strength',
    prompt: 'Start a beginner gym or home bodyweight strength workout',
    icon: Icons.fitness_center_rounded,
  ),
  _StarterGoal(
    label: 'Calm skin routine',
    prompt: 'Reduce pimples and acne breakouts with a gentle routine',
    icon: Icons.face_retouching_natural_outlined,
  ),
  _StarterGoal(
    label: 'Exam focus',
    prompt: 'Stay focused for upcoming exams without late-night burnout',
    icon: Icons.menu_book_rounded,
  ),
  _StarterGoal(
    label: 'Daily hydration',
    prompt: 'Remember to drink more water consistently each day',
    icon: Icons.water_drop_outlined,
  ),
];

const List<int> _timeBudgetOptions = <int>[10, 15, 20, 30, 45];

/// Natural-language prompt input screen for custom AI or fallback pathways.
class CreatePathwayScreen extends ConsumerStatefulWidget {
  const CreatePathwayScreen({super.key});

  static const int minPromptLength = 10;
  static const int maxPromptLength = 300;

  @override
  ConsumerState<CreatePathwayScreen> createState() =>
      _CreatePathwayScreenState();
}

class _CreatePathwayScreenState extends ConsumerState<CreatePathwayScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _promptController = TextEditingController();

  late String _experienceLevel;
  late int _dailyAvailableMinutes;
  late String _environment;
  bool _preferReviewedFallback = false;
  bool _hasEditedPreferences = false;
  bool _submittedOnce = false;
  String? _syncedProfileKey;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(userProfileProvider);
    _applyProfileDefaults(profile);
  }

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  void _applyProfileDefaults(UserProfile? profile) {
    final level = profile?.experienceLevel.trim().toLowerCase() ?? 'beginner';
    _experienceLevel = kExperienceLevels.any((c) => c.value == level)
        ? level
        : 'beginner';
    final minutes = profile?.dailyAvailableMinutes ?? 15;
    _dailyAvailableMinutes = minutes > 0 ? minutes : 15;
    _environment = _normalizeEnvironment(profile?.environment);
    _syncedProfileKey = _profileKey(profile);
  }

  String _profileKey(UserProfile? profile) {
    if (profile == null) return 'null';
    return '${profile.id}:${profile.experienceLevel}:'
        '${profile.dailyAvailableMinutes}:${profile.environment}';
  }

  String _normalizeEnvironment(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    for (final option in kEnvironmentOptions) {
      if (option.value == normalized) return option.value;
    }
    if (normalized.contains('gym')) return 'gym';
    if (normalized.contains('basic')) return 'home_basic_gear';
    return 'home_no_equipment';
  }

  String? _validatePrompt(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty ||
        trimmed.length < CreatePathwayScreen.minPromptLength) {
      return 'Please enter at least '
          '${CreatePathwayScreen.minPromptLength} characters.';
    }
    if (trimmed.length > CreatePathwayScreen.maxPromptLength) {
      return 'Keep your goal within '
          '${CreatePathwayScreen.maxPromptLength} characters.';
    }
    return null;
  }

  void _selectStarter(_StarterGoal starter) {
    _promptController.value = TextEditingValue(
      text: starter.prompt,
      selection: TextSelection.collapsed(offset: starter.prompt.length),
    );
    _formKey.currentState?.validate();
    setState(() {});
  }

  Future<void> _submit() async {
    setState(() => _submittedOnce = true);
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    FocusScope.of(context).unfocus();

    final request = PathwayGenerationRequest(
      prompt: _promptController.text.trim(),
      experienceLevel: _experienceLevel,
      dailyAvailableMinutes: _dailyAvailableMinutes,
      environment: _environment,
      preferReviewedFallback: _preferReviewedFallback,
    );

    final adoptedTitle = await Navigator.of(context).push<String?>(
      MaterialPageRoute<String?>(
        builder: (_) => AiGeneratingScreen(request: request),
      ),
    );

    if (!mounted || adoptedTitle == null) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(content: Text('Adopted "$adoptedTitle"')));
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider);
    final profileKey = _profileKey(profile);
    if (!_hasEditedPreferences && profileKey != _syncedProfileKey) {
      _applyProfileDefaults(profile);
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;
    final trimmedLen = _promptController.text.trim().length;

    final timeOptions = <int>{
      ..._timeBudgetOptions,
      _dailyAvailableMinutes,
    }.toList()..sort();

    return Scaffold(
      appBar: AppBar(title: const Text('Create Custom Pathway')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          autovalidateMode: _submittedOnce
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: SingleChildScrollView(
            padding: AppSpacing.screenPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'What habit do you want to build?',
                  style: textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Tell BloomPath what feels hardest right now (${CreatePathwayScreen.minPromptLength}–${CreatePathwayScreen.maxPromptLength} characters).',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Semantics(
                  label: 'Goal prompt input',
                  child: TextFormField(
                    key: const Key('custom_pathway_prompt_field'),
                    controller: _promptController,
                    minLines: 3,
                    maxLines: 5,
                    maxLength: CreatePathwayScreen.maxPromptLength,
                    textCapitalization: TextCapitalization.sentences,
                    validator: _validatePrompt,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText:
                          'e.g. I keep waking up at 3 am and want a calmer wind-down before bed',
                      errorMaxLines: 2,
                      counterText:
                          '$trimmedLen / ${CreatePathwayScreen.maxPromptLength}',
                      suffixIcon: _promptController.text.isNotEmpty
                          ? IconButton(
                              key: const Key('clear_prompt_button'),
                              tooltip: 'Clear goal',
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: () {
                                _promptController.clear();
                                setState(() {});
                              },
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Quick starter goals',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: _starterGoals.map((starter) {
                    return ActionChip(
                      avatar: Icon(
                        starter.icon,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      label: Text(starter.label),
                      onPressed: () => _selectStarter(starter),
                    );
                  }).toList(),
                ),
                const SizedBox(height: AppSpacing.lg),
                Card(
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.tune_rounded,
                              size: 18,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Schedule & setup overrides',
                                style: textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (_hasEditedPreferences)
                              TextButton(
                                key: const Key('reset_preferences_button'),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.sm,
                                  ),
                                ),
                                onPressed: () {
                                  setState(() {
                                    _hasEditedPreferences = false;
                                    _applyProfileDefaults(profile);
                                  });
                                },
                                child: const Text('Reset'),
                              )
                            else
                              Text(
                                'Optional',
                                style: textTheme.labelSmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Pre-filled from your profile. Adjust anytime for this goal.',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Experience level',
                          style: textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          children: kExperienceLevels.map((option) {
                            return ChoiceChip(
                              label: Text(option.label),
                              selected: _experienceLevel == option.value,
                              onSelected: (_) {
                                setState(() {
                                  _hasEditedPreferences = true;
                                  _experienceLevel = option.value;
                                });
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Daily time',
                          style: textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          children: timeOptions.map((minutes) {
                            final label = minutes >= 45
                                ? '$minutes+ min'
                                : '$minutes min';
                            return ChoiceChip(
                              label: Text(label),
                              selected: _dailyAvailableMinutes == minutes,
                              onSelected: (_) {
                                setState(() {
                                  _hasEditedPreferences = true;
                                  _dailyAvailableMinutes = minutes;
                                });
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Environment',
                          style: textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          children: kEnvironmentOptions.map((option) {
                            return ChoiceChip(
                              label: Text(option.label),
                              selected: _environment == option.value,
                              onSelected: (_) {
                                setState(() {
                                  _hasEditedPreferences = true;
                                  _environment = option.value;
                                });
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        SwitchListTile.adaptive(
                          key: const Key('prefer_reviewed_fallback_switch'),
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            'Offline / Reviewed Match Mode',
                            style: textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            'Match directly from reviewed templates without calling AI.',
                            style: textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          value: _preferReviewedFallback,
                          onChanged: (value) {
                            setState(() => _preferReviewedFallback = value);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Container(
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
                        Icons.health_and_safety_outlined,
                        size: 20,
                        color: isDark
                            ? AppColors.warningDark
                            : AppColors.warning,
                      ),
                      const SizedBox(width: AppSpacing.sm + 4),
                      Expanded(
                        child: Text(
                          'Wellness & habit guidance only — BloomPath never diagnoses medical conditions, suggests prescriptions, or creates extreme diets.',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurface,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton.icon(
                  key: const Key('generate_pathway_button'),
                  onPressed: _submit,
                  icon: Icon(
                    _preferReviewedFallback
                        ? Icons.verified_outlined
                        : Icons.auto_awesome,
                  ),
                  label: Text(
                    _preferReviewedFallback
                        ? 'Find Matching Plan'
                        : 'Generate Pathway',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
