import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:url_launcher/url_launcher.dart';
import '../../theme/theme.dart';
import '../../models/customer.dart';
import '../../models/customer_contact.dart';
import '../../models/customer_tag.dart';
import '../../models/project.dart';
import '../../providers/workspace_provider.dart';
import '../../services/service_locator.dart';
import '../../widgets/adaptive_navigation.dart';

import '../../utils/project_terminology.dart';
import '../../widgets/projects/embedded_project_list.dart';
import '../../widgets/customers/customer_type_badge.dart';
import '../../widgets/customers/customer_status_badge.dart';
import '../../widgets/customers/customer_tag_chip.dart';
import '../../widgets/customers/customer_messages_tab.dart';
import '../../widgets/customers/customer_files_tab.dart';
import '../../widgets/customers/customer_locations_tab.dart';
import '../../widgets/customer_form_popup.dart';
import '../../widgets/common/breadcrumb_bar.dart';
import '../../widgets/common/entity_detail_layout.dart';
import '../../widgets/notes/entity_notes_tab.dart';
import '../../widgets/common/entity_archive_actions.dart';
import '../../widgets/common/entity_archived_badge.dart';
import '../../widgets/adaptive_map_widget.dart';
import '../../services/geocoding_service.dart';

class CustomerDetailScreen extends StatefulWidget {
  final String customerId;

  const CustomerDetailScreen({
    super.key,
    required this.customerId,
  });

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  dynamic get _customerService => ServiceLocator.customerService;
  final dynamic _tagService = ServiceLocator.customerTagService;
  Customer? _customer;
  Customer? _parentCustomer;
  List<Customer> _childCustomers = [];
  List<CustomerTag> _customerTags = [];
  bool _isLoading = true;
  late final Stream<List<Project>> _customerProjectsStream = _customerService
      .getCustomerProjects(widget.customerId);
  final GeocodingService _geocodingService = GeocodingService();
  Future<({double latitude, double longitude})?>? _businessLocationFuture;

  Color get _surfaceText => Theme.of(context).colorScheme.onSurface;
  Color get _surfaceMutedText => Theme.of(context).colorScheme.onSurfaceVariant;
  Color get _surfaceContainer =>
      Theme.of(context).colorScheme.surfaceContainerHighest;
  Color get _surfaceBorder => Theme.of(context).colorScheme.outlineVariant;

  @override
  void initState() {
    super.initState();
    _loadCustomer();
  }

  Future<void> _loadCustomer() async {
    try {
      final customer = await _customerService.getCustomer(widget.customerId);

      // Load parent if exists
      Customer? parent;
      if (customer?.parentCustomerId != null) {
        parent = await _customerService.getParentCustomer(
          customer!.parentCustomerId!,
        );
      }

      // Load children
      final children = customer != null
          ? await _customerService.getChildCustomers(
              widget.customerId,
              customer.workspaceId,
            )
          : <Customer>[];

      // Load tags
      final tags = customer != null && customer.tagIds.isNotEmpty
          ? await _tagService.getTagsByIds(
              customer.workspaceId,
              customer.tagIds,
            )
          : <CustomerTag>[];

      if (mounted) {
        setState(() {
          _customer = customer;
          _parentCustomer = parent;
          _childCustomers = children;
          _customerTags = tags;
          _isLoading = false;
          _businessLocationFuture =
              customer?.fullAddress != null &&
                  customer!.fullAddress!.trim().isNotEmpty
              ? _geocodeBusinessLocation(customer.fullAddress!)
              : null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: SelectableText(
              'No se ha podido cargar el cliente: $e',
              style: const TextStyle(color: Colors.white),
            ),
            backgroundColor: AppColors.error,
            duration: const Duration(seconds: 10),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final projectTerminology = context
        .watch<WorkspaceProvider>()
        .projectTerminology;

    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_customer == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Cliente')),
        body: const Center(child: Text('Cliente no encontrado')),
      );
    }

    return DefaultTabController(
      length: 6,
      child: TabSwitchNotifier(
        child: Scaffold(
          body: NestedScrollView(
            headerSliverBuilder: (context, innerBoxIsScrolled) {
              return [
                SliverAppBar(
                  title: Text(_customer!.companyName ?? _customer!.name),
                  pinned: true,
                  floating: true,
                  forceElevated: innerBoxIsScrolled,
                  actions: [
                    IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: () async {
                        await showCustomerFormPopup(
                          context,
                          customerId: widget.customerId,
                        );
                        _loadCustomer();
                      },
                    ),
                    IconButton(
                      icon: Icon(
                        _customer!.isActive
                            ? Icons.archive_outlined
                            : Icons.unarchive,
                      ),
                      tooltip: _customer!.isActive
                          ? 'Archivar cliente'
                          : 'Restaurar cliente',
                      onPressed: _toggleCustomerArchive,
                    ),
                  ],
                  bottom: TabBar(
                    isScrollable: true,
                    padding: EdgeInsets.zero,
                    tabAlignment: TabAlignment.start,
                    tabs: [
                      const Tab(icon: Icon(Icons.badge_outlined), text: 'Detalles'),
                      const Tab(icon: Icon(Icons.inbox_outlined), text: 'Bandeja de entrada'),
                      const Tab(icon: Icon(Icons.folder_outlined), text: 'Archivos'),
                      const Tab(icon: Icon(Icons.sticky_note_2_outlined), text: 'Notas'),
                      const Tab(icon: Icon(Icons.place_outlined), text: 'Ubicaciones'),
                      Tab(icon: const Icon(Icons.work_outline), text: projectTerminology),
                    ],
                  ),
                ),
                SliverToBoxAdapter(
                  child: BreadcrumbBar(
                    items: [
                      BreadcrumbItem(
                        label: 'Clientes',
                        onTap: () => context.go('/customers'),
                      ),
                      BreadcrumbItem(
                        label: _customer!.companyName ?? _customer!.name,
                      ),
                    ],
                  ),
                ),
              ];
            },
            body: TabBarView(
              physics: const NeverScrollableScrollPhysics(),
              children: [
                // Details Tab
                _buildDetailsTab(),

                // Inbox Tab
                CustomerMessagesTab(customer: _customer!),

                // Documents Tab

                // Files Tab
                CustomerFilesTab(customer: _customer!),

                // Notes Tab
                EntityNotesTab(
                  workspaceId: _customer!.workspaceId,
                  entityType: 'customer',
                  entityId: _customer!.id,
                ),

                // Locations Tab
                CustomerLocationsTab(
                  customer: _customer!,
                  parentCustomer: _parentCustomer,
                  childCustomers: _childCustomers,
                ),

                // Jobs Tab
                _buildJobsTab(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailsTab() {
    final projectTerminology = context
        .watch<WorkspaceProvider>()
        .projectTerminology;
    final activeContacts = _customer!.getActiveContacts();

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.base),
      children: [
        // Status and type badges
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            CustomerStatusBadge(status: _customer!.status),
            CustomerTypeBadge(customerType: _customer!.customerType),
            if (!_customer!.isActive) const EntityArchivedBadge(),
          ],
        ),

        // Tags Section (Phase 1)
        if (_customerTags.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _customerTags.map((tag) {
              return CustomerTagChip(tag: tag, small: false);
            }).toList(),
          ),
        ],
        const SizedBox(height: 24),
        EntityDetailResponsiveGrid(
          minCardWidth: 340,
          children: [
            _buildBusinessInformationCard(),
            _buildBusinessLocationCard(),
          ],
        ),
        const SizedBox(height: 16),
        _buildContactsSection(activeContacts),
        const SizedBox(height: 16),
        const EntityDetailSectionHeader(title: 'Actividad'),
        const SizedBox(height: 12),
        _buildActivityCard(projectTerminology),
      ],
    );
  }

  Widget _buildBusinessInformationCard() {
    return EntityDetailCard(
      title: 'Información de la empresa',
      icon: Icons.business_center_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCompactInfoItem(
            icon: Icons.account_balance,
            label: 'Situación fiscal',
            value: _customer!.taxExempt ? 'Exento de impuestos' : 'Sujeto a impuestos',
          ),
          const SizedBox(height: 8),
          if (_customer!.businessPhone != null &&
              _customer!.businessPhone!.isNotEmpty)
            EntityDetailInfoRow(
              icon: Icons.phone_outlined,
              label: 'Teléfono de la empresa',
              value: _customer!.businessPhone!,
              onTap: () => _launchUri(
                Uri(scheme: 'tel', path: _customer!.businessPhone!),
              ),
              actionIcon: Icons.call_outlined,
              actionTooltip: 'Llamar al teléfono de empresa',
            ),
          if (_customer!.businessEmail != null &&
              _customer!.businessEmail!.isNotEmpty)
            EntityDetailInfoRow(
              icon: Icons.email_outlined,
              label: 'Correo de la empresa',
              value: _customer!.businessEmail!,
              onTap: () => _launchUri(
                Uri(scheme: 'mailto', path: _customer!.businessEmail!),
              ),
              actionIcon: Icons.email_outlined,
              actionTooltip: 'Enviar correo al contacto de empresa',
            ),
          if (_customer!.website != null &&
              _customer!.website!.isNotEmpty)
            EntityDetailInfoRow(
              icon: Icons.language,
              label: 'Sitio web',
              value: _customer!.website!,
              maxLines: 1,
              onTap: () => _launchWebsite(_customer!.website!),
              actionIcon: Icons.open_in_new,
              actionTooltip: 'Abrir sitio web',
            ),
          if (_customer!.accountOwnerId != null &&
              _customer!.accountOwnerId!.isNotEmpty)
            EntityDetailInfoRow(
              icon: Icons.manage_accounts_outlined,
              label: 'Responsable de la cuenta',
              value: _customer!.accountOwnerId!,
            ),
          if (_parentCustomer != null)
            EntityDetailInfoRow(
              icon: Icons.account_tree_outlined,
              label: 'Empresa matriz',
              value: _parentCustomer!.businessDisplayName,
            ),
          if (_childCustomers.isNotEmpty)
            EntityDetailInfoRow(
              icon: Icons.apartment_outlined,
              label: 'Empresas filiales',
              value: _childCustomers
                  .map((c) => c.businessDisplayName)
                  .join(', '),
            ),
          if (_customer!.notes != null && _customer!.notes!.isNotEmpty) ...[
            const Divider(height: 24),
            Text(
              'Notas',
              style: TextStyle(
                fontSize: 12,
                color: _surfaceMutedText,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _customer!.notes!,
              style: TextStyle(fontSize: 14, color: _surfaceText, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCompactInfoItem({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: _surfaceMutedText),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 11, color: _surfaceMutedText),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                color: _surfaceText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBusinessLocationCard() {
    final hasAddress =
        _customer!.fullAddress != null &&
        _customer!.fullAddress!.trim().isNotEmpty;

    return EntityDetailCard(
      title: 'Ubicación de la empresa',
      icon: Icons.location_on_outlined,
      trailing: IconButton(
        onPressed: () => DefaultTabController.of(context).animateTo(4),
        tooltip: 'Abrir la pestaña Ubicaciones',
        icon: const Icon(Icons.place_outlined, size: 18),
        visualDensity: VisualDensity.compact,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasAddress)
            EntityDetailInfoRow(
              icon: Icons.home_work_outlined,
              label: 'Dirección de la empresa',
              value: _customer!.fullAddress!,
            )
          else
            EntityDetailInfoRow(
              icon: Icons.home_work_outlined,
              label: 'Dirección de la empresa',
              value: 'No se ha añadido la dirección de la empresa',
            ),
          if (hasAddress) ...[
            const SizedBox(height: 12),
            _buildBusinessLocationMap(_customer!.fullAddress!),
          ],
        ],
      ),
    );
  }

  Widget _buildBusinessLocationMap(String address) {
    final mapFuture =
        _businessLocationFuture ?? _geocodeBusinessLocation(address);

    return FutureBuilder<({double latitude, double longitude})?>(
      future: mapFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            height: 160,
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: _surfaceBorder),
            ),
            child: const Center(child: CircularProgressIndicator()),
          );
        }

        final coordinates = snapshot.data;
        if (coordinates == null) {
          return Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: _surfaceBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.map_outlined, size: 18, color: _surfaceMutedText),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'No hay vista previa del mapa para esta dirección.',
                    style: TextStyle(fontSize: 13, color: _surfaceMutedText),
                  ),
                ),
              ],
            ),
          );
        }

        return ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: SizedBox(
            height: 160,
            child: AdaptiveMapWidget(
              address: address,
              latitude: coordinates.latitude,
              longitude: coordinates.longitude,
              height: 160,
              zoom: 14,
              markerTitle: _customer!.businessDisplayName,
            ),
          ),
        );
      },
    );
  }

  Widget _buildContactsSection(List<CustomerContact> contacts) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const EntityDetailSectionHeader(title: 'Contactos'),
            const Spacer(),
            TextButton.icon(
              onPressed: () async {
                await showCustomerFormPopup(
                  context,
                  customerId: widget.customerId,
                  initialStep: 1,
                );
                _loadCustomer();
              },
              icon: const Icon(Icons.edit, size: 16),
              label: const Text('Gestionar'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        EntityDetailResponsiveGrid(
          minCardWidth: 260,
          children: contacts.isEmpty
              ? [_buildEmptyContactCard()]
              : List<Widget>.generate(
                  contacts.length,
                  (index) => _buildContactCard(contacts[index], index),
                ),
        ),
      ],
    );
  }

  Widget _buildContactCard(CustomerContact contact, int index) {
    return EntityDetailCard(
      title: 'Contacto ${index + 1}',
      icon: Icons.person_outline,
      trailing: contact.isPrimary
          ? Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'Principal',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSecondaryContainer,
              ),
            ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            contact.name,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: _surfaceText,
            ),
          ),
          if (contact.title != null && contact.title!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              contact.title!,
              style: TextStyle(fontSize: 14, color: _surfaceMutedText),
            ),
          ],
          const SizedBox(height: 12),
          if (contact.phone != null && contact.phone!.isNotEmpty)
            EntityDetailInfoRow(
              icon: Icons.phone_outlined,
              label: 'Teléfono',
              value: contact.phone!,
              onTap: () => _launchUri(Uri(scheme: 'tel', path: contact.phone!)),
              actionIcon: Icons.call_outlined,
              actionTooltip: 'Llamar al contacto',
            ),
          if (contact.mobilePhone != null && contact.mobilePhone!.isNotEmpty)
            EntityDetailInfoRow(
              icon: Icons.phone_android_outlined,
              label: 'Móvil',
              value: contact.mobilePhone!,
              onTap: () => _launchUri(
                Uri(scheme: 'tel', path: contact.mobilePhone!),
              ),
              actionIcon: Icons.call_outlined,
              actionTooltip: 'Llamar al móvil del contacto',
            ),
          if (contact.email != null && contact.email!.isNotEmpty)
            EntityDetailInfoRow(
              icon: Icons.email_outlined,
              label: 'Correo',
              value: contact.email!,
              onTap: () =>
                  _launchUri(Uri(scheme: 'mailto', path: contact.email!)),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyContactCard() {
    return EntityDetailCard(
      title: 'Contacto 1',
      icon: Icons.person_outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'No hay contactos activos',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: _surfaceText,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Añade al menos un contacto para que las comunicaciones tengan un responsable claro.',
            style: TextStyle(
              fontSize: 14,
              color: _surfaceMutedText,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityCard(String projectTerminology) {
    return EntityDetailCard(
      title: 'Actividad',
      icon: Icons.timeline_outlined,
      child: FutureBuilder<Map<String, dynamic>>(
        future: _getCustomerActivity(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Center(child: CircularProgressIndicator()),
            );
          }

          final activity = snapshot.data!;
          return Column(
            children: [
              EntityDetailInfoRow(
                icon: Icons.work_outline,
                label: 'Total de $projectTerminology',
                value: '${activity['projectCount']}',
              ),
              EntityDetailInfoRow(
                icon: Icons.update_outlined,
                label: 'Cliente actualizado',
                value: timeago.format(_customer!.updatedAt),
              ),
              if (activity['lastActivity'] != null)
                EntityDetailInfoRow(
                  icon: Icons.history,
                  label: 'Última actividad',
                  value: timeago.format(activity['lastActivity'] as DateTime),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildJobsTab() {
    final singularTerminology = singularProjectTerminology(
      context.watch<WorkspaceProvider>().projectTerminology,
    );

    return EmbeddedProjectList(
      projectStream: _customerProjectsStream,
      createProjectCustomerId: widget.customerId,
      createProjectLabel:
          'Crear $singularTerminology para ${_customer!.businessDisplayName}',
      animatedCreateButton: true,
    );
  }

  Future<Map<String, dynamic>> _getCustomerActivity() async {
    final projects = await _customerService
        .getCustomerProjects(widget.customerId)
        .first;
    final lastActivity = await _customerService.getLastActivityDate(
      widget.customerId,
    );

    return {
      'projectCount': projects.length,
      'lastActivity': lastActivity,
    };
  }

  Future<({double latitude, double longitude})?> _geocodeBusinessLocation(
    String address,
  ) {
    return _geocodingService.geocodeAddress(address);
  }

  Future<void> _toggleCustomerArchive() async {
    final customer = _customer;
    if (customer == null) return;

    return EntityArchiveActions.toggle(
      context: context,
      entityLabel: 'customer',
      isActive: customer.isActive,
      archive: () => _customerService.archiveCustomer(widget.customerId),
      restore: () => _customerService.restoreCustomer(widget.customerId),
      afterToggle: _loadCustomer,
      confirm: true,
      errorAction: 'actualizar el cliente',
    );
  }

  Future<void> _launchUri(Uri uri, {LaunchMode? mode}) async {
    await launchUrl(uri, mode: mode ?? LaunchMode.platformDefault);
  }

  Future<void> _launchWebsite(String rawUrl) async {
    final trimmed = rawUrl.trim();
    final parsed = Uri.tryParse(trimmed);
    final uri = parsed == null
        ? Uri.parse('https://$trimmed')
        : (parsed.hasScheme ? parsed : Uri.parse('https://$trimmed'));
    await _launchUri(uri, mode: LaunchMode.externalApplication);
  }
}
