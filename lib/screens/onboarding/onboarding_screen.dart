import 'dart:async';
import 'package:taskfleet_ops/utils/user_facing_error.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:file_picker/file_picker.dart';
import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';
import '../../providers/chrome_provider.dart';
import '../../providers/workspace_provider.dart';
import '../../models/user_role.dart';
import '../../models/workspace_role_template.dart';
import '../../services/service_locator.dart';
import '../../services/geocoding_service.dart';
import '../../services/supabase/invitation_service.dart';
import '../../theme/theme.dart';
import '../../utils/currency_utils.dart';
import '../../utils/app_logger.dart';
import '../../utils/timezone_options.dart';
import '../../widgets/project_form_popup.dart';

import 'package:taskfleet_ops/widgets/forms/stacked_field.dart';

/// Onboarding's hero brand blue — used across the dark hero panels and
/// gradients. Deliberately not in AppColors: it's unique to this screen's
/// marketing-style chrome.
const _onboardingBlue = Color(0xFF0D4F8B);

/// Team invite entry for onboarding
class _TeamInviteEntry {
  String email = '';
  UserRole role = UserRole.fieldTechnician;
}

class OnboardingScreen extends StatefulWidget {
  /// When true, creates a new workspace instead of updating the existing one.
  final bool isNewWorkspace;

  const OnboardingScreen({super.key, this.isNewWorkspace = false});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentStep = 0;
  bool _isLoading = false;

  static const int _totalSteps = 5;

  // Step 1: Company name (welcome)
  final _companyNameController = TextEditingController();
  final _startingSerialNumberController = TextEditingController();

  // Step 3: Business location + timezone + currency
  final _businessAddressController = TextEditingController();
  final GeocodingService _geocodingService = GeocodingService();
  Timer? _addressSuggestionDebounce;
  List<AddressSuggestion> _addressSuggestions = const [];
  bool _isLoadingAddressSuggestions = false;
  bool _isSettingAddressFromSuggestion = false;
  String _selectedTimezone = TimezoneOptions.defaultTimezone;
  String _selectedCurrencyCode = 'EUR';

  // Company logo upload (optional, shown in welcome step)
  Uint8List? _logoBytes;
  String? _logoFileName;

  // Step 6: Invite team (optional)
  final List<_TeamInviteEntry> _teamInvites = [_TeamInviteEntry()];

  // Step 7: Create project (optional) - handled via popup

  @override
  void initState() {
    super.initState();
    _businessAddressController.addListener(_onBusinessAddressChanged);
    _loadExistingData();
  }

  Future<void> _loadExistingData() async {
    final authProvider = context.read<AuthProvider>();

    // Refresh user to ensure we have the latest workspace ID
    await authProvider.refreshUser();

    final workspaceId = authProvider.appUser?.currentWorkspaceId;

    if (workspaceId != null && workspaceId.isNotEmpty) {
      final data =
          await ServiceLocator.workspaceService.getWorkspace(workspaceId).first;

      if (data != null && mounted) {
        if (widget.isNewWorkspace) {
          // For new workspace, only pre-fill timezone and location from current workspace
          setState(() {
            final timezone = data['timezone'] as String?;
            if (TimezoneOptions.isValid(timezone)) {
              _selectedTimezone = timezone!;
            }
            final address = data['companyAddress'] as String?;
            if (address != null && address.trim().isNotEmpty) {
              _businessAddressController.text = address;
            }
          });
        } else {
          setState(() {
            _companyNameController.text = data['name'] ?? '';
            final address = data['companyAddress'] as String?;
            if (address != null && address.trim().isNotEmpty) {
              _businessAddressController.text = address;
            }
            final timezone = data['timezone'] as String?;
            if (TimezoneOptions.isValid(timezone)) {
              _selectedTimezone = timezone!;
            }
            final startingSerial = data['startingProjectSerialNumber'];
            if (startingSerial != null) {
              _startingSerialNumberController.text = startingSerial.toString();
            }
          });
        }
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _companyNameController.dispose();
    _startingSerialNumberController.dispose();
    _addressSuggestionDebounce?.cancel();
    _businessAddressController.removeListener(_onBusinessAddressChanged);
    _businessAddressController.dispose();
    super.dispose();
  }

  void _onBusinessAddressChanged() {
    if (_isSettingAddressFromSuggestion) return;
    final query = _businessAddressController.text.trim();
    _addressSuggestionDebounce?.cancel();

    if (query.length < 3) {
      if (_addressSuggestions.isNotEmpty || _isLoadingAddressSuggestions) {
        setState(() {
          _addressSuggestions = const [];
          _isLoadingAddressSuggestions = false;
        });
      }
      return;
    }

    _addressSuggestionDebounce = Timer(const Duration(milliseconds: 350), () {
      _fetchAddressSuggestions(query);
    });
  }

  Future<void> _fetchAddressSuggestions(String query) async {
    if (!mounted) return;
    setState(() => _isLoadingAddressSuggestions = true);

    final suggestions = await _geocodingService.searchAddressSuggestions(query);
    if (!mounted) return;

    if (_businessAddressController.text.trim() != query) {
      setState(() => _isLoadingAddressSuggestions = false);
      return;
    }

    setState(() {
      _addressSuggestions = suggestions;
      _isLoadingAddressSuggestions = false;
    });
  }

  void _selectAddressSuggestion(AddressSuggestion suggestion) {
    _isSettingAddressFromSuggestion = true;
    final typedQuery = _businessAddressController.text.trim();
    _businessAddressController.text = suggestion.singleLineAddress(
      typedQuery: typedQuery,
    );
    _businessAddressController.selection = TextSelection.fromPosition(
      TextPosition(offset: _businessAddressController.text.length),
    );
    setState(() {
      _addressSuggestions = const [];
      _isLoadingAddressSuggestions = false;
    });
    _isSettingAddressFromSuggestion = false;
    FocusScope.of(context).unfocus();
  }

  void _nextStep() {
    if (_currentStep < _totalSteps - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      setState(() {
        _currentStep++;
      });
    } else {
      _completeOnboarding();
    }
  }

  void _previousStep() {
    if (_currentStep > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      setState(() {
        _currentStep--;
      });
    }
  }

  void _skipStep() {
    _nextStep();
  }

  bool _canProceed() {
    switch (_currentStep) {
      case 0: // Welcome & company name
        return _companyNameController.text.trim().isNotEmpty;
      case 1: // Business location
        return _businessAddressController.text.trim().isNotEmpty &&
            TimezoneOptions.isValid(_selectedTimezone);
      case 2: // Appearance
      case 3: // Invite team
      case 4: // Create project
        return true;
      default:
        return false;
    }
  }

  String _validationMessageForStep() {
    switch (_currentStep) {
      case 0:
        return 'Escribe el nombre de tu empresa para continuar';
      case 1:
        if (_businessAddressController.text.trim().isEmpty) {
          return 'Escribe la dirección de tu empresa para continuar';
        }
        return 'Elige una zona horaria válida para continuar';
      default:
        return 'Completa este paso para continuar';
    }
  }

  bool _isOptionalStep() {
    if (widget.isNewWorkspace) {
      // For new workspace creation, all steps after company name are optional
      return _currentStep >= 1;
    }
    return _currentStep >= 2;
  }

  String _stepLabel(int step) {
    const labels = [
      'Datos de la empresa',
      'Ubicación',
      'Apariencia',
      'Invitar al equipo',
      'Empezar',
    ];
    return labels[step];
  }

  Future<void> _pickLogo() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        withData: true,
      );

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if (file.bytes != null) {
          setState(() {
            _logoBytes = file.bytes;
            _logoFileName = file.name;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              UserFacingError.uiMessage(e, action: 'seleccionar la imagen'),
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  void _removeLogo() {
    setState(() {
      _logoBytes = null;
      _logoFileName = null;
    });
  }

  void _addInviteField() {
    setState(() {
      _teamInvites.add(_TeamInviteEntry());
    });
  }

  void _removeInviteField(int index) {
    if (_teamInvites.length > 1) {
      setState(() {
        _teamInvites.removeAt(index);
      });
    }
  }

  Future<String?> _uploadLogo(String workspaceId) async {
    if (_logoBytes == null) return null;

    try {
      final extension = _logoFileName?.split('.').last ?? 'png';
      final fileName =
          'logo_${DateTime.now().millisecondsSinceEpoch}.$extension';
      final path = '$workspaceId/$fileName';

      debugPrint(
        'Uploading logo to ${SupabaseConfig.workspaceLogosBucket}/$path',
      );

      await Supabase.instance.client.storage
          .from(SupabaseConfig.workspaceLogosBucket)
          .uploadBinary(
            path,
            _logoBytes!,
            fileOptions: FileOptions(
              contentType: 'image/$extension',
              upsert: true,
            ),
          );

      final url = Supabase.instance.client.storage
          .from(SupabaseConfig.workspaceLogosBucket)
          .getPublicUrl(path);

      debugPrint('Logo uploaded successfully: $url');
      return url;
    } catch (e, stack) {
      debugPrint('Error uploading logo: $e');
      debugPrint('Stack trace: $stack');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Aviso: no se ha podido subir el logotipo. Puedes añadirlo más tarde en los ajustes.',
            ),
            backgroundColor: AppColors.warning,
          ),
        );
      }
      return null;
    }
  }

  /// Sends invitations for every team member added during onboarding.
  /// Returns the list of emails that failed so the caller can surface them.
  Future<List<String>> _sendInvitations(
    String workspaceId,
    String invitedBy,
  ) async {
    final invitationService = SupabaseInvitationService();
    final failed = <String>[];
    List<WorkspaceRoleTemplate> templates = const [];

    try {
      templates = await ServiceLocator.roleTemplateService.getTemplates(
        workspaceId: workspaceId,
      );
    } catch (e, stack) {
      AppLogger.error(
        'Error loading role templates for onboarding invites',
        error: e,
        stackTrace: stack,
        metadata: {'workspaceId': workspaceId},
      );
    }

    for (final invite in _teamInvites) {
      final email = invite.email.trim();
      if (email.isEmpty || !_isValidEmail(email)) continue;

      final template = _resolveInviteTemplate(templates, invite.role);
      try {
        await invitationService.inviteUser(
          workspaceId: workspaceId,
          email: email,
          role: template?.legacyRole ?? invite.role,
          invitedBy: invitedBy,
          interfaceMode: template?.defaultInterfaceMode ??
              (invite.role == UserRole.fieldTechnician ? 'field' : 'manager'),
          roleTemplateId: template?.id,
        );
      } catch (e, stack) {
        AppLogger.error(
          'Error sending invitation',
          error: e,
          stackTrace: stack,
          metadata: {'email': email, 'workspaceId': workspaceId},
        );
        failed.add(email);
      }
    }
    return failed;
  }

  WorkspaceRoleTemplate? _resolveInviteTemplate(
    List<WorkspaceRoleTemplate> templates,
    UserRole role,
  ) {
    final matches =
        templates.where((template) => template.role == role).toList();
    if (matches.isEmpty) return null;

    matches.sort((a, b) {
      if (a.isSystem == b.isSystem) return 0;
      return a.isSystem ? -1 : 1;
    });
    return matches.first;
  }

  bool _isValidEmail(String email) {
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    return emailRegex.hasMatch(email);
  }

  Future<void> _completeOnboarding({bool createProject = false}) async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final authProvider = context.read<AuthProvider>();

      // Refresh user to ensure we have the latest workspace ID
      await authProvider.refreshUser();

      final userId = authProvider.appUser?.id;
      String? workspaceId;

      if (widget.isNewWorkspace) {
        // Create a new workspace first
        if (userId == null) {
          throw Exception('Usuario no autenticado');
        }

        workspaceId = await ServiceLocator.workspaceService.createWorkspace(
          name: _companyNameController.text.trim(),
          ownerId: userId,
          timezone: _selectedTimezone,
        );
      } else {
        workspaceId = authProvider.appUser?.currentWorkspaceId;
      }

      if (workspaceId == null || workspaceId.isEmpty) {
        throw Exception(
          'No se ha encontrado ningún espacio de trabajo. Prueba a cerrar sesión y volver a iniciarla.',
        );
      }

      // Upload logo if provided
      String? logoUrl;
      if (_logoBytes != null) {
        logoUrl = await _uploadLogo(workspaceId);
      }

      final businessAddress = _businessAddressController.text.trim();
      final startingProjectSerialNumber =
          _startingSerialNumberController.text.trim().isEmpty
              ? null
              : int.tryParse(_startingSerialNumberController.text.trim());

      final updateData = <String, dynamic>{
        'name': _companyNameController.text.trim(),
        'company_type': 'other',
        if (businessAddress.isNotEmpty) 'company_address': businessAddress,
        'timezone': _selectedTimezone,
        'currency_code': _selectedCurrencyCode,
        'onboarding_completed': true,
        'updated_at': DateTime.now().toIso8601String(),
        'project_terminology': 'Trabajos',
        if (startingProjectSerialNumber != null)
          'starting_project_serial_number': startingProjectSerialNumber,
      };

      if (logoUrl != null) {
        updateData['avatar_url'] = logoUrl;
      }

      await Supabase.instance.client
          .from('workspaces')
          .update(updateData)
          .eq('id', workspaceId);

      List<String> failedInvites = const [];
      if (userId != null) {
        failedInvites = await _sendInvitations(workspaceId, userId);
      }

      if (mounted) {
        // For new workspace, switch to it before navigating
        if (widget.isNewWorkspace) {
          await authProvider.switchWorkspace(workspaceId);
          if (!mounted) return;
          await context.read<WorkspaceProvider>().loadWorkspaces(userId!);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Espacio de trabajo creado')),
          );
        } else if (userId != null) {
          // Standard onboarding (first-time user): we just rewrote
          // workspace fields (project_terminology, etc.)
          // but the WorkspaceProvider still has stale membership data from
          // before the update, so the dashboard would show pre-onboarding
          // terminology ("project" instead of the chosen "Jobs"). Reload
          // so the provider sees the freshly saved values.
          await context.read<WorkspaceProvider>().loadWorkspaces(userId);
          if (!mounted) return;
        }

        if (failedInvites.isNotEmpty && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: AppColors.warning,
              duration: const Duration(seconds: 8),
              content: Text(
                'No se han podido enviar las invitaciones a: ${failedInvites.join(', ')}. Puedes volver a intentarlo desde los ajustes del espacio de trabajo.',
              ),
            ),
          );
        }

        context.go('/');

        // If user chose to create a project, show the popup after a short delay
        if (createProject) {
          Future.delayed(const Duration(milliseconds: 500), () {
            if (mounted) {
              showProjectFormPopup(context);
            }
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              UserFacingError.uiMessage(e, action: 'completar esta acción'),
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0a1628), _onboardingBlue, Color(0xFF1565a8)],
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _GridPainter())),
            SafeArea(
              child: Column(
                children: [
                  // Progress indicator
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            if (widget.isNewWorkspace)
                              Padding(
                                padding:
                                    const EdgeInsets.only(right: AppSpacing.md),
                                child: IconButton(
                                  icon: Icon(
                                    Icons.close,
                                    color: AppColors.textOnDark.withValues(
                                      alpha: 0.7,
                                    ),
                                  ),
                                  onPressed: () => context.go('/'),
                                  tooltip: 'Cancelar',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                ),
                              ),
                            for (int i = 0; i < _totalSteps; i++) ...[
                              Expanded(
                                child: Container(
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: i <= _currentStep
                                        ? AppColors.textOnDark
                                        : AppColors.textOnDark.withValues(
                                            alpha: 0.3,
                                          ),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              if (i < _totalSteps - 1) const SizedBox(width: 4),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Paso ${_currentStep + 1} de $_totalSteps: ${_stepLabel(_currentStep)}',
                          style: TextStyle(
                            color: AppColors.textOnDark.withValues(alpha: 0.7),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Page content
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _buildWelcomeStep(),
                        _buildTimezoneStep(),
                        _buildAppearanceStep(),
                        _buildInviteTeamStep(),
                        _buildGetStartedStep(),
                      ],
                    ),
                  ),

                  // Navigation buttons
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Row(
                      children: [
                        if (_currentStep > 0)
                          TextButton(
                            onPressed: _previousStep,
                            child: Text(
                              'Atrás',
                              style: TextStyle(
                                color: AppColors.textOnDark.withValues(
                                  alpha: 0.7,
                                ),
                              ),
                            ),
                          ),
                        const Spacer(),
                        // "Skip setup" for new workspace — creates workspace with minimal config
                        if (widget.isNewWorkspace &&
                            _currentStep > 0 &&
                            _currentStep < _totalSteps - 1)
                          Padding(
                            padding:
                                const EdgeInsets.only(right: AppSpacing.md),
                            child: TextButton(
                              onPressed: _isLoading
                                  ? null
                                  : () => _completeOnboarding(),
                              child: Text(
                                'Omitir configuración',
                                style: TextStyle(
                                  color: AppColors.textOnDark.withValues(
                                    alpha: 0.7,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (_isOptionalStep() && _currentStep < _totalSteps - 1)
                          Padding(
                            padding:
                                const EdgeInsets.only(right: AppSpacing.md),
                            child: TextButton(
                              onPressed: _skipStep,
                              child: Text(
                                'Omitir',
                                style: TextStyle(
                                  color: AppColors.textOnDark.withValues(
                                    alpha: 0.7,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (_currentStep < _totalSteps - 1)
                          ElevatedButton(
                            onPressed: _isLoading
                                ? null
                                : () {
                                    if (!_canProceed()) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            _validationMessageForStep(),
                                          ),
                                          backgroundColor: AppColors.warning,
                                        ),
                                      );
                                      return;
                                    }
                                    _nextStep();
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.surface,
                              foregroundColor: _onboardingBlue,
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.xxl,
                                vertical: AppSpacing.base,
                              ),
                            ),
                            child: _isLoading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text(
                                    'Continuar',
                                    style: TextStyle(
                                      fontWeight: AppTextWeights.semibold,
                                    ),
                                  ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Step 1: Welcome & Company Name
  Widget _buildWelcomeStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.isNewWorkspace
                ? 'Configura tu nuevo espacio de trabajo'
                : '¡Te damos la bienvenida a MantenimientoRed! 👋',
            style: const TextStyle(
              color: AppColors.textOnDark,
              fontSize: 28,
              fontWeight: AppTextWeights.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            widget.isNewWorkspace
                ? 'Configura tu nuevo espacio de trabajo en unos pocos pasos.'
                : 'Vamos a configurar tu espacio de trabajo en unos pocos pasos.',
            style: TextStyle(
              color: AppColors.textOnDark.withValues(alpha: 0.7),
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 32),

          // Company name
          StackedField(
            label: 'Nombre de la empresa',
            labelColor: AppColors.textOnDark.withValues(alpha: 0.85),
            child: TextField(
              controller: _companyNameController,
              decoration: InputDecoration(
                hintText: 'Escribe el nombre de tu empresa',
                hintStyle: TextStyle(color: AppColors.textSecondary),
                border: const OutlineInputBorder(
                  borderRadius:
                      BorderRadius.all(Radius.circular(AppRadius.r12)),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: AppColors.surface,
                prefixIcon: const Icon(Icons.business_outlined),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 24),

          Text(
            'Logotipo de la empresa (opcional)',
            style: TextStyle(
              color: AppColors.textOnDark.withValues(alpha: 0.85),
              fontSize: 15,
              fontWeight: AppTextWeights.semibold,
            ),
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: _pickLogo,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.glassHighlight,
                borderRadius: BorderRadius.circular(AppRadius.r12),
                border: Border.all(
                    color: AppColors.textOnDark.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: Container(
                      width: 56,
                      height: 56,
                      color: AppColors.textOnDark.withValues(alpha: 0.08),
                      child: _logoBytes != null
                          ? Image.memory(_logoBytes!, fit: BoxFit.cover)
                          : Icon(
                              Icons.image_outlined,
                              color:
                                  AppColors.textOnDark.withValues(alpha: 0.7),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _logoBytes != null
                          ? 'Logotipo seleccionado${_logoFileName != null ? ': $_logoFileName' : ''}'
                          : 'Sube el logotipo de tu empresa (PNG/JPG)',
                      style: TextStyle(
                        color: AppColors.textOnDark.withValues(alpha: 0.9),
                        fontSize: 14,
                      ),
                    ),
                  ),
                  if (_logoBytes != null)
                    IconButton(
                      onPressed: _removeLogo,
                      icon: const Icon(Icons.close),
                      color: AppColors.textOnDark.withValues(alpha: 0.7),
                    )
                  else
                    Icon(
                      Icons.upload_file,
                      color: AppColors.textOnDark.withValues(alpha: 0.7),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Step 3: Business location + timezone
  Widget _buildTimezoneStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '¿Cuál es la dirección de tu empresa?',
            style: TextStyle(
              color: AppColors.textOnDark,
              fontSize: 28,
              fontWeight: AppTextWeights.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'La zona horaria se aplica a los avisos, los plazos y los partes de trabajo',
            style: TextStyle(
              color: AppColors.textOnDark.withValues(alpha: 0.7),
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 32),
          StackedField(
            label: 'Dirección de la empresa',
            labelColor: AppColors.textOnDark.withValues(alpha: 0.85),
            child: TextField(
              controller: _businessAddressController,
              decoration: InputDecoration(
                hintText: 'Calle Mayor, 1, 28000 Madrid',
                hintStyle: TextStyle(color: AppColors.textSecondary),
                border: const OutlineInputBorder(
                  borderRadius:
                      BorderRadius.all(Radius.circular(AppRadius.r12)),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: AppColors.surface,
                prefixIcon: const Icon(Icons.location_on_outlined),
                suffixIcon: _isLoadingAddressSuggestions
                    ? const Padding(
                        padding: EdgeInsets.all(AppSpacing.md),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : null,
              ),
            ),
          ),
          if (_addressSuggestions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.r12),
              ),
              child: Column(
                children: _addressSuggestions.map((suggestion) {
                  final condensedSuggestion = suggestion.singleLineAddress(
                    typedQuery: _businessAddressController.text.trim(),
                  );
                  return ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.place_outlined,
                      color: _onboardingBlue,
                    ),
                    title: Text(
                      condensedSuggestion,
                      style: const TextStyle(fontSize: 14),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => _selectAddressSuggestion(suggestion),
                  );
                }).toList(),
              ),
            ),
          ],
          const SizedBox(height: 16),
          StackedField(
            label: 'Zona horaria',
            labelColor: AppColors.textOnDark.withValues(alpha: 0.85),
            child: DropdownButtonFormField<String>(
              borderRadius: AppRadius.cardRadius,
              initialValue: _selectedTimezone,
              decoration: const InputDecoration(
                border: OutlineInputBorder(
                  borderRadius:
                      BorderRadius.all(Radius.circular(AppRadius.r12)),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: AppColors.surface,
                prefixIcon: Icon(Icons.schedule),
              ),
              items: TimezoneOptions.common.map((tz) {
                return DropdownMenuItem<String>(
                  value: tz.id,
                  child: Text(tz.label),
                );
              }).toList(),
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _selectedTimezone = value;
                });
              },
            ),
          ),
          const SizedBox(height: 20),
          StackedField(
            label: 'Moneda',
            labelColor: AppColors.textOnDark.withValues(alpha: 0.85),
            child: DropdownButtonFormField<String>(
              borderRadius: AppRadius.cardRadius,
              initialValue: _selectedCurrencyCode,
              decoration: const InputDecoration(
                border: OutlineInputBorder(
                  borderRadius:
                      BorderRadius.all(Radius.circular(AppRadius.r12)),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: AppColors.surface,
                prefixIcon: Icon(Icons.monetization_on_outlined),
              ),
              items: CurrencyUtils.getCurrencies().map((currency) {
                return DropdownMenuItem<String>(
                  value: currency.code,
                  child: Text(
                    '${currency.symbol} ${currency.code} - ${currency.name}',
                  ),
                );
              }).toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _selectedCurrencyCode = value);
                }
              },
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Se usa en los importes de partidas y costes.',
            style: TextStyle(
              color: AppColors.textOnDark.withValues(alpha: 0.7),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 20),
          StackedField(
            label: 'Número de serie inicial de los trabajos (opcional)',
            labelColor: AppColors.textOnDark.withValues(alpha: 0.85),
            child: TextField(
              controller: _startingSerialNumberController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                hintText: 'p. ej., 100',
                hintStyle: TextStyle(color: AppColors.textSecondary),
                border: const OutlineInputBorder(
                  borderRadius:
                      BorderRadius.all(Radius.circular(AppRadius.r12)),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: AppColors.surface,
                prefixIcon: const Icon(Icons.numbers_outlined),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Solo afecta a los números de serie de los trabajos nuevos.',
            style: TextStyle(
              color: AppColors.textOnDark.withValues(alpha: 0.7),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  // Step 5 (index): Appearance (Optional)
  Widget _buildAppearanceStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Hazlo tuyo',
            style: TextStyle(
              color: AppColors.textOnDark,
              fontSize: 28,
              fontWeight: AppTextWeights.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Elige el aspecto de la interfaz; puedes cambiarlo cuando quieras.',
            style: TextStyle(
              color: AppColors.textOnDark.withValues(alpha: 0.7),
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 32),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: AppColors.glassHighlight,
              borderRadius: BorderRadius.circular(AppRadius.r16),
              border: Border.all(
                  color: AppColors.textOnDark.withValues(alpha: 0.22)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Apariencia',
                  style: TextStyle(
                    color: AppColors.textOnDark.withValues(alpha: 0.95),
                    fontSize: 15,
                    fontWeight: AppTextWeights.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Controla la combinación de colores de la barra de herramientas y la cabecera.',
                  style: TextStyle(
                    color: AppColors.textOnDark.withValues(alpha: 0.55),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 16),
                Consumer<ChromeProvider>(
                  builder: (context, chromeProvider, _) =>
                      SegmentedButton<bool>(
                    style: SegmentedButton.styleFrom(
                      backgroundColor: AppColors.textOnDark.withValues(
                        alpha: 0.08,
                      ),
                      selectedBackgroundColor: AppColors.surface,
                      selectedForegroundColor: _onboardingBlue,
                      foregroundColor: AppColors.textOnDark,
                    ),
                    segments: const [
                      ButtonSegment(
                        value: true,
                        label: Text('Oscuro'),
                        icon: Icon(Icons.dark_mode_outlined),
                      ),
                      ButtonSegment(
                        value: false,
                        label: Text('Claro'),
                        icon: Icon(Icons.light_mode_outlined),
                      ),
                    ],
                    selected: {chromeProvider.isDarkChrome},
                    onSelectionChanged: (values) =>
                        chromeProvider.setDarkChrome(values.first),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Step 8: Invite Team (Optional)
  Widget _buildInviteTeamStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Invita a tu equipo',
            style: TextStyle(
              color: AppColors.textOnDark,
              fontSize: 28,
              fontWeight: AppTextWeights.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Opcional: añade miembros del equipo para empezar juntos',
            style: TextStyle(
              color: AppColors.textOnDark.withValues(alpha: 0.7),
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 32),

          // Invite entries
          ...List.generate(_teamInvites.length, (index) {
            final invite = _teamInvites[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.base),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.base),
                decoration: BoxDecoration(
                  color: AppColors.glassHighlight,
                  borderRadius: BorderRadius.circular(AppRadius.r12),
                  border: Border.all(
                      color: AppColors.textOnDark.withValues(alpha: 0.2)),
                ),
                child: Column(
                  children: [
                    // Email input
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: TextField(
                        decoration: const InputDecoration(
                          hintText: 'Correo electrónico',
                          border: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.all(Radius.circular(AppRadius.sm)),
                            borderSide: BorderSide.none,
                          ),
                          filled: true,
                          fillColor: AppColors.surface,
                          prefixIcon: Icon(Icons.email_outlined),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: AppSpacing.base,
                            vertical: AppSpacing.md,
                          ),
                        ),
                        keyboardType: TextInputType.emailAddress,
                        onChanged: (value) => invite.email = value,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Role selector and remove button
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                            ),
                            child: DropdownButton<UserRole>(
                              borderRadius: AppRadius.cardRadius,
                              value: invite.role,
                              isExpanded: true,
                              underline: const SizedBox(),
                              items: [
                                UserRole.admin,
                                UserRole.projectManager,
                                UserRole.fieldTechnician,
                              ].map((role) {
                                return DropdownMenuItem(
                                  value: role,
                                  child: Text(role.displayName),
                                );
                              }).toList(),
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => invite.role = value);
                                }
                              },
                            ),
                          ),
                        ),
                        if (_teamInvites.length > 1) ...[
                          const SizedBox(width: 8),
                          IconButton(
                            onPressed: () => _removeInviteField(index),
                            icon: const Icon(Icons.remove_circle_outline),
                            color: AppColors.error,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),

          // Add more button
          Center(
            child: TextButton.icon(
              onPressed: _addInviteField,
              icon: Icon(
                Icons.add,
                color: AppColors.textOnDark.withValues(alpha: 0.7),
              ),
              label: Text(
                'Añadir otro',
                style: TextStyle(
                  color: AppColors.textOnDark.withValues(alpha: 0.7),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Step 7: Get Started (Optional - Create Project or Skip)
  Widget _buildGetStartedStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '¡Todo listo!',
            style: TextStyle(
              color: AppColors.textOnDark,
              fontSize: 28,
              fontWeight: AppTextWeights.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Elige cómo quieres empezar',
            style: TextStyle(
              color: AppColors.textOnDark.withValues(alpha: 0.7),
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 48),

          // Create first project option
          InkWell(
            onTap: () => _completeOnboarding(createProject: true),
            borderRadius: BorderRadius.circular(AppRadius.r16),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.xl),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.r16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: _onboardingBlue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppRadius.r12),
                    ),
                    child: const Icon(
                      Icons.add_business_outlined,
                      size: 28,
                      color: _onboardingBlue,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Crear tu primer trabajo',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: AppTextWeights.bold,
                            color: _onboardingBlue,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Empieza ya con un nuevo trabajo',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward, color: _onboardingBlue),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Explore first option
          InkWell(
            onTap: () => _completeOnboarding(createProject: false),
            borderRadius: BorderRadius.circular(AppRadius.r16),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.xl),
              decoration: BoxDecoration(
                color: AppColors.glassHighlight,
                borderRadius: BorderRadius.circular(AppRadius.r16),
                border: Border.all(
                  color: AppColors.textOnDark.withValues(alpha: 0.3),
                  width: 2,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: AppColors.glassHighlight,
                      borderRadius: BorderRadius.circular(AppRadius.r12),
                    ),
                    child: Icon(
                      Icons.explore_outlined,
                      size: 28,
                      color: AppColors.textOnDark.withValues(alpha: 0.9),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Omitir y explorar primero',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: AppTextWeights.bold,
                            color: AppColors.textOnDark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Echa un vistazo antes de crear tu primer trabajo',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.textOnDark.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward,
                    color: AppColors.textOnDark.withValues(alpha: 0.7),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 32),

          // Loading indicator when completing
          if (_isLoading)
            const Center(
              child: CircularProgressIndicator(color: AppColors.textOnDark),
            ),
        ],
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.textOnDark.withValues(alpha: 0.03)
      ..strokeWidth = 1;

    const spacing = 50.0;

    for (double x = 0; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }

    for (double y = 0; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
