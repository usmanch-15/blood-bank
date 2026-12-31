import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../constants/app_colors.dart';
import '../../../models/donation_model.dart';
import '../../../utils/feedback.dart';
import '../../../utils/paginated_query.dart';
import '../../../widgets/premium_states.dart';
import 'widgets/admin_console_ui.dart';

class AdminWebDonations extends StatefulWidget {
  const AdminWebDonations({super.key});

  @override
  State<AdminWebDonations> createState() => _AdminWebDonationsState();
}

class _AdminWebDonationsState extends State<AdminWebDonations> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _bloodGroupFilter = 'All';
  String _sortBy = 'Newest First';

  static const int _pageSize = 25;

  final List<String> _bloodGroups = [
    'All',
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];
  final List<String> _sortOptions = [
    'Newest First',
    'Oldest First',
    'Most Points',
  ];

  late var _pager = _buildPager();

  PaginatedQuery<DonationModel> _buildPager() {
    final String orderField =
        _sortBy == 'Most Points' ? 'pointsEarned' : 'donationDate';
    final bool descending = _sortBy != 'Oldest First';

    return PaginatedQuery<DonationModel>(
      pageSize: _pageSize,
      queryBuilder:
          () => FirebaseFirestore.instance
              .collection('donations')
              .orderBy(orderField, descending: descending),
      fromDoc: (d) => DonationModel.fromFirestore(d.data(), d.id),
    );
  }

  void _onSortChanged(String? value) {
    if (value == null) return;
    setState(() {
      _sortBy = value;
      _pager = _buildPager();
    });
    _pager.loadNextPage().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() => _searchQuery = _searchController.text.toLowerCase());
    });
    _pager.loadNextPage().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          child: AdminPageHeader(
            eyebrow: 'Donations',
            title: 'Donation Records',
            subtitle: 'Complete history of all recorded blood donations',
            actions: [_buildSummaryCards()],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: LayoutBuilder(
            builder:
                (context, constraints) => Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width:
                          constraints.maxWidth > 680
                              ? constraints.maxWidth - 310
                              : constraints.maxWidth,
                      child: _searchField(),
                    ),
                    _dropdownFilter(
                      value: _bloodGroupFilter,
                      items: _bloodGroups,
                      onChanged: (v) => setState(() => _bloodGroupFilter = v!),
                    ),
                    _dropdownFilter(
                      value: _sortBy,
                      items: _sortOptions,
                      onChanged: _onSortChanged,
                    ),
                  ],
                ),
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Builder(
              builder: (context) {
                if (_pager.items.isEmpty && _pager.isLoading) {
                  return const PremiumLoading(rows: 4);
                }
                if (_pager.items.isEmpty && _pager.error != null) {
                  return _errorWidget(_pager.error!);
                }

                var donations = _pager.items;
                if (_searchQuery.isNotEmpty) {
                  donations =
                      donations
                          .where(
                            (d) =>
                                d.donorName.toLowerCase().contains(
                                  _searchQuery,
                                ) ||
                                d.bloodGroup.toLowerCase().contains(
                                  _searchQuery,
                                ) ||
                                d.location.toLowerCase().contains(_searchQuery),
                          )
                          .toList();
                }

                if (_bloodGroupFilter != 'All') {
                  donations =
                      donations
                          .where((d) => d.bloodGroup == _bloodGroupFilter)
                          .toList();
                }

                if (donations.isEmpty) {
                  return _emptyState();
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        '${donations.length} donation${donations.length == 1 ? '' : 's'} loaded'
                        '${_pager.hasMore ? ' (more available)' : ''}',
                        style: t.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Expanded(
                      child: AdminPanelCard(
                        width: double.infinity,
                        padding: EdgeInsets.zero,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: DataTable(
                                    headingRowColor: WidgetStateProperty.all(
                                      c.surfaceContainerHighest.withValues(
                                        alpha: 0.55,
                                      ),
                                    ),
                                    headingTextStyle: t.labelMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: c.onSurfaceVariant,
                                    ),
                                    dataTextStyle: t.bodySmall?.copyWith(
                                      color: c.onSurface,
                                    ),
                                    columnSpacing: 24,
                                    horizontalMargin: 20,
                                    columns: const [
                                      DataColumn(label: Text('Donor')),
                                      DataColumn(label: Text('Blood Group')),
                                      DataColumn(label: Text('Location')),
                                      DataColumn(label: Text('Date')),
                                      DataColumn(label: Text('Points Earned')),
                                      DataColumn(label: Text('Health Data')),
                                    ],
                                    rows:
                                        donations
                                            .map((d) => _buildRow(d))
                                            .toList(),
                                  ),
                                ),
                                if (_pager.hasMore)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 16,
                                    ),
                                    child: Center(
                                      child:
                                          _pager.isLoading
                                              ? const SizedBox(
                                                width: 24,
                                                height: 24,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              )
                                              : OutlinedButton.icon(
                                                onPressed: () async {
                                                  await _pager.loadNextPage();
                                                  if (mounted) setState(() {});
                                                },
                                                icon: const Icon(
                                                  Icons.expand_more,
                                                ),
                                                label: const Text('Load More'),
                                              ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  DataRow _buildRow(DonationModel d) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final warningTone = AppColors.adaptiveWarning(context);
    final infoTone = AppColors.adaptiveInfo(context);

    return DataRow(
      cells: [
        DataCell(
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: c.primaryContainer,
                child: Text(
                  d.donorName.isNotEmpty ? d.donorName[0].toUpperCase() : '?',
                  style: TextStyle(
                    color: c.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                d.donorName,
                style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        DataCell(
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: c.primaryContainer.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              d.bloodGroup,
              textDirection: TextDirection.ltr,
              style: t.labelSmall?.copyWith(
                color: c.onPrimaryContainer,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.location_on, size: 14, color: c.onSurfaceVariant),
              const SizedBox(width: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  d.location,
                  style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        DataCell(
          Text(
            _formatDate(d.donationDate),
            style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
          ),
        ),
        DataCell(
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: warningTone.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.stars, size: 14, color: warningTone),
                const SizedBox(width: 4),
                Text(
                  '+${d.pointsEarned}',
                  style: t.labelSmall?.copyWith(
                    color: warningTone,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
        DataCell(
          d.healthCheckData != null && d.healthCheckData!.isNotEmpty
              ? TextButton.icon(
                onPressed: () => _showHealthData(d),
                icon: Icon(Icons.monitor_heart, size: 16, color: infoTone),
                label: Text('View', style: TextStyle(color: infoTone)),
              )
              : Text('—', style: TextStyle(color: c.onSurfaceVariant)),
        ),
      ],
    );
  }

  void _showHealthData(DonationModel d) {
    final c = Theme.of(context).colorScheme;
    showDialog(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.monitor_heart, color: c.primary),
                const SizedBox(width: 10),
                Expanded(child: Text('Health Data — ${d.donorName}')),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children:
                  d.healthCheckData!.entries
                      .map(
                        (e) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Text(
                                '${e.key}: ',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Expanded(child: Text('${e.value}')),
                            ],
                          ),
                        ),
                      )
                      .toList(),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Close'),
              ),
            ],
          ),
    );
  }

  Widget _buildSummaryCards() {
    return FutureBuilder<List<AggregateQuerySnapshot>>(
      future: Future.wait([
        FirebaseFirestore.instance.collection('donations').count().get(),
        FirebaseFirestore.instance
            .collection('donations')
            .aggregate(sum('pointsEarned'))
            .get(),
        FirebaseFirestore.instance
            .collection('users')
            .where('isDonor', isEqualTo: true)
            .count()
            .get(),
      ]),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(AppFeedback.message(snapshot.error!));
        }
        if (!snapshot.hasData) {
          return const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          );
        }
        final totalDonations = snapshot.data?[0].count ?? 0;
        final totalPoints =
            (snapshot.data?[1].getSum('pointsEarned') ?? 0).toInt();
        final registeredDonors = snapshot.data?[2].count ?? 0;

        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _miniCard(
              'Total',
              '$totalDonations',
              Icons.favorite,
              AppColors.primaryRed,
            ),
            _miniCard(
              'Registered Donors',
              '$registeredDonors',
              Icons.people,
              AppColors.adaptiveInfo(context),
            ),
            _miniCard(
              'Points Given',
              '$totalPoints',
              Icons.stars,
              AppColors.adaptiveWarning(context),
            ),
          ],
        );
      },
    );
  }

  Widget _miniCard(String label, String value, IconData icon, Color color) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: t.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              Text(
                label,
                style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _searchField() {
    final c = Theme.of(context).colorScheme;
    return TextField(
      controller: _searchController,
      decoration: InputDecoration(
        hintText: 'Search by donor name, blood group or location...',
        prefixIcon: Icon(Icons.search, color: c.onSurfaceVariant, size: 20),
        suffixIcon:
            _searchQuery.isNotEmpty
                ? IconButton(
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: () => _searchController.clear(),
                )
                : null,
        isDense: true,
      ),
    );
  }

  Widget _dropdownFilter({
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    final t = Theme.of(context).textTheme;
    return AdminFilterBox(
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          icon: const Icon(Icons.keyboard_arrow_down, size: 20),
          items:
              items
                  .map(
                    (i) =>
                        DropdownMenuItem(value: i, child: Text(i, style: t.bodySmall)),
                  )
                  .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _errorWidget(Object error) {
    return PremiumErrorState(
      message: AppFeedback.message(error),
      onRetry: () {
        setState(() => _pager = _buildPager());
        _pager.loadNextPage().then((_) {
          if (mounted) setState(() {});
        });
      },
    );
  }

  Widget _emptyState() {
    return PremiumEmptyState(
      icon: Icons.favorite_border,
      title:
          _searchQuery.isNotEmpty
              ? 'No donations match your search'
              : 'No donation records yet',
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day} ${_month(date.month)} ${date.year}';
  }

  String _month(int m) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return months[m - 1];
  }
}
