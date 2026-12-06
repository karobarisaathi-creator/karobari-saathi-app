import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/models/account_model.dart';
import 'package:account_app/core/services/database_service.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/theme/app_theme.dart';
import 'package:account_app/core/widgets/party_card.dart';
import 'package:account_app/core/widgets/search_sort_bar.dart';
import 'package:account_app/core/utils/formatters.dart';
import 'package:account_app/core/utils/party_summary_utils.dart';
import 'package:account_app/features/accounts/add_party_screen.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// گاہک منتخب کرنے کی شیٹ — نقد گاہک یا موجودہ پارٹیوں میں سے کوئی ایک۔
/// نتیجہ: منتخب Account، یا null اگر نقد گاہک چنا گیا ہو۔
class CustomerPickResult {
  final Account? account;
  final bool isCashCustomer;
  CustomerPickResult({this.account, this.isCashCustomer = false});
}

Future<CustomerPickResult?> showCustomerPickerSheet(
  BuildContext context, {
  Set<String> excludedAccountIds = const {},
}) {
  return showModalBottomSheet<CustomerPickResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => CustomerPickerSheet(excludedAccountIds: excludedAccountIds),
  );
}

class CustomerPickerSheet extends StatefulWidget {
  final Set<String> excludedAccountIds;

  const CustomerPickerSheet({super.key, this.excludedAccountIds = const {}});

  @override
  State<CustomerPickerSheet> createState() => _CustomerPickerSheetState();
}

class _CustomerPickerSheetState extends State<CustomerPickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final isUrdu = Provider.of<LanguageService>(context).isUrdu;
    final databaseService = Provider.of<DatabaseService>(
      context,
      listen: false,
    );

    final parties = PartySummaryUtils.filterPartyAccounts(
      databaseService.getAccounts(),
    )
        .where((a) => !widget.excludedAccountIds.contains(a.id))
        .where(
          (a) =>
              _query.isEmpty ||
              a.name.toLowerCase().contains(_query.toLowerCase()) ||
              Formatters.phoneMatchesSearch(a.phone, _query),
        )
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

    final contentHeight = MediaQuery.of(context).size.height * 0.78;

    return Container(
      constraints: BoxConstraints(maxHeight: contentHeight),
      decoration: const BoxDecoration(
        color: Color(0xFFEEF2F5),
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: UrduAwareText(
                      isUrdu ? 'گاہک / پارٹی منتخب کریں' : 'Select Party / Customer',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.darkColor,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded,
                        color: AppTheme.darkColor, size: 22),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).viewInsets.bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: SearchSortBar(
                                  controller: _searchController,
                                  padding: EdgeInsets.zero,
                                  hintText: isUrdu
                                      ? 'نام یا فون سے تلاش کریں...'
                                      : 'Search by name or phone...',
                                  onSearchChanged: (v) =>
                                      setState(() => _query = v),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Material(
                                color: AppTheme.themeColor,
                                borderRadius: BorderRadius.circular(16),
                                child: InkWell(
                                  onTap: () async {
                                    Navigator.pop(context);
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const AddPartyScreen(),
                                      ),
                                    );
                                  },
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    height: 42,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12),
                                    alignment: Alignment.center,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          PhosphorIcons.userPlus(
                                            PhosphorIconsStyle.bold,
                                          ),
                                          color: Colors.white,
                                          size: 17,
                                        ),
                                        const SizedBox(width: 5),
                                        UrduAwareText(
                                          isUrdu ? 'نیا پارٹی' : 'Add Party',
                                          style: TextStyle(
                                            fontFamily:
                                                isUrdu ? 'NooriNastaleeq' : null,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (parties.isNotEmpty)
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        itemCount: parties.length,
                        itemBuilder: (context, index) {
                          final account = parties[index];
                          return PartyCard(
                            key: ValueKey(account.id),
                            party: account,
                            onView: () => Navigator.pop(
                              context,
                              CustomerPickResult(account: account),
                            ),
                            onMessage: () => Navigator.pop(
                              context,
                              CustomerPickResult(account: account),
                            ),
                          );
                        },
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
                        child: UrduAwareText(
                          isUrdu ? 'کوئی پارٹی نہیں ملی' : 'No parties found',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
