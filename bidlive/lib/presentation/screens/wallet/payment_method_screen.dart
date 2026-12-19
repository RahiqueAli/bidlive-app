import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/loading_overlay.dart';

class PaymentMethodScreen extends ConsumerStatefulWidget {
  final double amount;

  const PaymentMethodScreen({super.key, required this.amount});

  @override
  ConsumerState<PaymentMethodScreen> createState() => _PaymentMethodScreenState();
}

class _PaymentMethodScreenState extends ConsumerState<PaymentMethodScreen> {
  bool _isLoading = false;
  String _selectedMethod = 'upi';
  String _selectedUpiApp = 'Google Pay';
  final _upiIdCtrl = TextEditingController();
  final _utrCtrl = TextEditingController();

  static const _upiApps = [
    'Google Pay',
    'PhonePe',
    'Paytm',
    'BHIM',
  ];

  @override
  void dispose() {
    _upiIdCtrl.dispose();
    _utrCtrl.dispose();
    super.dispose();
  }

  double get _amountInr => widget.amount * AppConstants.usdToInrRate;

  String _buildUpiUri() {
    final note = Uri.encodeComponent(
      'BidLive Wallet Top-Up (${_upiIdCtrl.text.trim().isNotEmpty ? _upiIdCtrl.text.trim() : _selectedUpiApp})',
    );
    final payeeName = Uri.encodeComponent(AppConstants.merchantName);
    return 'upi://pay?pa=${AppConstants.merchantUpiId}&pn=$payeeName&am=${_amountInr.toStringAsFixed(2)}&cu=INR&tn=$note';
  }

  Future<void> _copyText(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _handlePayPressed() async {
    if (_selectedMethod == 'upi') {
      final upiId = _upiIdCtrl.text.trim();
      if (upiId.isNotEmpty && (!upiId.contains('@') || upiId.length < 5)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please enter a valid UPI ID (e.g. name@okaxis)'),
            backgroundColor: AppTheme.error,
          ),
        );
        return;
      }

      final confirmed = await _showUpiConfirmDialog();
      if (confirmed != true) return;
    }

    await _processPayment();
  }

  Future<bool?> _showUpiConfirmDialog() {
    final upiUri = _buildUpiUri();
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.qr_code_2, color: AppTheme.primaryOrange),
            const SizedBox(width: 8),
            Text('Pay with $_selectedUpiApp'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Amount: \$${widget.amount.toStringAsFixed(2)} (₹${_amountInr.toStringAsFixed(2)})',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text('Payee: ${AppConstants.merchantName}'),
              Text('UPI ID: ${AppConstants.merchantUpiId}'),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'UPI Payment Link',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    SelectableText(
                      upiUri,
                      style: const TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _copyText(upiUri, 'UPI payment link copied!'),
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('Copy UPI Payment Link'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _utrCtrl,
                decoration: const InputDecoration(
                  labelText: 'UTR / Reference ID (optional)',
                  hintText: 'e.g. 412345678901',
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm Paid'),
          ),
        ],
      ),
    );
  }

  Future<void> _processPayment() async {
    setState(() => _isLoading = true);

    final result =
        await ref.read(userRepositoryProvider).topUpWallet(widget.amount);

    if (mounted) {
      setState(() => _isLoading = false);
      result.fold(
        (f) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(f.message), backgroundColor: AppTheme.error),
          );
        },
        (_) {
          final methodLabel = _selectedMethod == 'upi'
              ? ' via $_selectedUpiApp${_utrCtrl.text.trim().isNotEmpty ? ' (Ref: ${_utrCtrl.text.trim()})' : ''}'
              : '';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '\$${widget.amount.toStringAsFixed(2)} added to your wallet$methodLabel! 💰',
              ),
              backgroundColor: AppTheme.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/wallet');
          }
        },
      );
    }
  }

  Widget _buildPaymentOption(
      String id, String title, String subtitle, IconData icon) {
    final isSelected = _selectedMethod == id;
    return GestureDetector(
      onTap: () => setState(() => _selectedMethod = id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppTheme.primaryOrange : Colors.transparent,
            width: 2,
          ),
        ),
        child: Row(
          children: [
            Icon(icon,
                size: 32,
                color: isSelected ? AppTheme.primaryOrange : Colors.grey),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: Theme.of(context)
                          .textTheme
                          .bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            Icon(
              isSelected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: isSelected ? AppTheme.primaryOrange : Colors.grey,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUpiDetailsCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.primaryOrange.withOpacity(0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_outlined,
                  color: AppTheme.primaryOrange, size: 20),
              const SizedBox(width: 8),
              Text(
                'UPI Checkout',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                '₹${_amountInr.toStringAsFixed(0)}',
                style: const TextStyle(
                  color: AppTheme.primaryOrange,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _upiApps.map((app) {
              final selected = _selectedUpiApp == app;
              return ChoiceChip(
                label: Text(app),
                selected: selected,
                selectedColor: AppTheme.primaryOrange,
                labelStyle: TextStyle(
                  color: selected ? Colors.white : null,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                  fontSize: 12,
                ),
                onSelected: (_) => setState(() => _selectedUpiApp = app),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _upiIdCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Your UPI ID (optional)',
              hintText: 'yourname@okaxis / @ybl / @paytm',
              prefixIcon: Icon(Icons.alternate_email),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Pay to: ${AppConstants.merchantUpiId}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              TextButton.icon(
                onPressed: () =>
                    _copyText(AppConstants.merchantUpiId, 'Merchant UPI ID copied!'),
                icon: const Icon(Icons.copy, size: 14),
                label: const Text('Copy ID'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final buttonLabel = _selectedMethod == 'upi'
        ? 'Pay ₹${_amountInr.toStringAsFixed(0)} (\$${widget.amount.toStringAsFixed(2)}) via UPI'
        : 'Pay \$${widget.amount.toStringAsFixed(2)} Now';

    return LoadingOverlay(
      isLoading: _isLoading,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Payment Method'),
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('Select a Payment Method',
                style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(
              'You are adding \$${widget.amount.toStringAsFixed(2)} to your wallet.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            _buildPaymentOption(
              'upi',
              'UPI (GPay, PhonePe, Paytm, BHIM)',
              'Instant zero-fee bank transfer in INR',
              Icons.qr_code_scanner,
            ),
            if (_selectedMethod == 'upi') _buildUpiDetailsCard(),
            _buildPaymentOption(
              'card',
              'Credit / Debit Card',
              'Visa, MasterCard, Amex',
              Icons.credit_card,
            ),
            _buildPaymentOption(
              'paypal',
              'PayPal',
              'Pay securely via PayPal',
              Icons.paypal,
            ),
            _buildPaymentOption(
              'apple',
              'Apple Pay',
              'Quick and secure checkout',
              Icons.apple,
            ),
            const SizedBox(height: 24),
            PrimaryButton(
              onPressed: _handlePayPressed,
              label: buttonLabel,
            ),
          ],
        ),
      ),
    );
  }
}
