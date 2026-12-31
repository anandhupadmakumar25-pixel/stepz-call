import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';
import '../theme/app_theme.dart';
import 'glass/glass_card.dart';
import 'glass/gradient_button.dart';
import 'glass/animated_status_badge.dart';
import '../services/location_service.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/dashboard_provider.dart';
import '../../providers/lead_provider.dart';
import '../../models/attendance_model.dart';
import '../../models/lead_model.dart';

class StepzPunchWidget extends StatefulWidget {
  final bool compact;
  final VoidCallback? onAttendanceChanged;

  const StepzPunchWidget({
    super.key,
    this.compact = false,
    this.onAttendanceChanged,
  });

  @override
  State<StepzPunchWidget> createState() => _StepzPunchWidgetState();
}

class _StepzPunchWidgetState extends State<StepzPunchWidget> {
  Timer? _clockTimer;
  DateTime _currentTime = DateTime.now();

  Position? _currentPosition;
  bool _isDetectingGps = false;
  bool _isPunchBusy = false;
  String? _gpsError;

  BranchModel? _closestBranch;
  double? _distanceToClosestBranchMeters;
  bool _isInsideGeofence = false;

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _currentTime = DateTime.now());
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadAttendanceAndDetectGps();
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadAttendanceAndDetectGps() async {
    final attP = context.read<AttendanceProvider>();
    final leadP = context.read<LeadProvider>();
    await attP.fetchTodayStatus();
    await leadP.fetchBranches();
    await _detectLocation();
  }

  Future<void> _detectLocation() async {
    if (!mounted) return;
    setState(() {
      _isDetectingGps = true;
      _gpsError = null;
    });

    final result = await LocationService.getAccurateLocation();
    if (!mounted) return;

    if (result.success && result.position != null) {
      final pos = result.position!;
      final branches = context.read<LeadProvider>().branches;

      BranchModel? closest;
      double? minDistance;
      bool inFence = false;

      if (branches.isNotEmpty) {
        for (final b in branches) {
          if (b.geofenceEnabled && b.latitude != null && b.longitude != null) {
            final dist = LocationService.getDistanceBetween(
              pos.latitude,
              pos.longitude,
              b.latitude!,
              b.longitude!,
            );
            if (minDistance == null || dist < minDistance) {
              minDistance = dist;
              closest = b;
            }
          }
        }
        if (closest != null && minDistance != null) {
          final radius = closest.radiusMeters > 0 ? closest.radiusMeters : 100;
          final accuracyBuffer = (pos.accuracy > 0 && pos.accuracy <= 50.0)
              ? pos.accuracy.clamp(0.0, 15.0)
              : 0.0;
          inFence = minDistance <= (radius + accuracyBuffer);
        } else {
          // No geofence-enabled branch with coordinates configured
          inFence = true;
        }
      } else {
        inFence = true;
      }

      setState(() {
        _currentPosition = pos;
        _closestBranch = closest;
        _distanceToClosestBranchMeters = minDistance;
        _isInsideGeofence = inFence;
        _isDetectingGps = false;
      });
    } else {
      setState(() {
        _gpsError = result.errorMessage ?? 'Unable to detect device location.';
        _isDetectingGps = false;
      });
    }
  }

  Future<Map<String, String>?> _showFieldShopPopup({
    required bool isCheckOut,
    bool isEarlyCheckout = false,
    String shiftEnd = '',
    String initialShopName = '',
    String initialClientPhone = '',
    String initialAddress = '',
  }) async {
    final attP = context.read<AttendanceProvider>();
    final initialShops = await attP.fetchFieldShops(forAutocomplete: true);
    if (!mounted) return null;

    final shopNameCtrl = TextEditingController(text: initialShopName);
    final contactPersonCtrl = TextEditingController();
    final shopFocusNode = FocusNode();
    final phoneCtrl = TextEditingController(text: initialClientPhone);
    final fallbackGpsLabel = _currentPosition != null
        ? 'Live GPS: ${_currentPosition!.latitude.toStringAsFixed(5)}, ${_currentPosition!.longitude.toStringAsFixed(5)}'
        : '';
    final addressCtrl = TextEditingController(
      text: initialAddress.isNotEmpty ? initialAddress : fallbackGpsLabel,
    );
    final noteCtrl = TextEditingController();
    bool isResolvingAddress = _currentPosition != null;
    bool didTriggerResolve = false;
    String? errMsg;
    bool submitted = false;
    FieldShopModel? phoneMatchShop;

    String phoneTail(String raw) {
      final d = raw.replaceAll(RegExp(r'\D+'), '');
      if (d.length < 7) return '';
      return d.length >= 10 ? d.substring(d.length - 10) : d;
    }

    FieldShopModel? findByPhone(String raw) {
      final tail = phoneTail(raw);
      if (tail.isEmpty) return null;
      for (final s in initialShops) {
        if (phoneTail(s.clientPhone) == tail) {
          return s;
        }
      }
      return null;
    }

    FieldShopModel? findByExactName(String raw) {
      final clean = raw.trim().toLowerCase();
      if (clean.isEmpty) return null;
      for (final s in initialShops) {
        if (s.shopName.trim().toLowerCase() == clean) {
          return s;
        }
      }
      return null;
    }

    const double allowedClientRadiusMeters = 200.0;
    FieldShopModel? selectedShop;
    double? locationMismatchMeters;

    double? computeMismatchMeters(FieldShopModel? shop) {
      if (isCheckOut || shop == null || _currentPosition == null) return null;
      if (shop.latitude == null || shop.longitude == null) return null;
      final dist = Geolocator.distanceBetween(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        shop.latitude!,
        shop.longitude!,
      );
      final acc = _currentPosition!.accuracy;
      final buffer = (acc > 0 && acc <= 100.0) ? acc.clamp(0.0, 30.0) : 0.0;
      if (dist > allowedClientRadiusMeters + buffer) {
        return dist;
      }
      return null;
    }

    String formatDistanceLabel(double meters) {
      if (meters >= 1000) {
        return '${(meters / 1000).toStringAsFixed(2)} km';
      }
      return '${meters.round()} m';
    }

    final result = await showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          if (!didTriggerResolve && _currentPosition != null) {
            didTriggerResolve = true;
            attP
                .reverseGeocode(_currentPosition!.latitude, _currentPosition!.longitude)
                .then((resolved) {
              if (!ctx.mounted) return;
              setDlgState(() {
                if (resolved.isNotEmpty) {
                  addressCtrl.text = resolved;
                } else if (addressCtrl.text.trim().isEmpty && fallbackGpsLabel.isNotEmpty) {
                  addressCtrl.text = fallbackGpsLabel;
                }
                isResolvingAddress = false;
              });
            });
          }
          return Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: (isCheckOut ? AppColors.neonCoral : AppColors.neonCyan).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            isCheckOut ? Icons.logout_rounded : Icons.storefront_rounded,
                            color: isCheckOut ? AppColors.neonCoral : const Color(0xFF0284C7),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isCheckOut ? 'Field Visit Out' : 'Field Visit In',
                                style: GoogleFonts.inter(fontSize: 15.5, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                              ),
                              Text(
                                'Select a saved client/site or enter a new one',
                                style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20, color: Color(0xFF64748B)),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, fieldConstraints) {
                        return RawAutocomplete<FieldShopModel>(
                          textEditingController: shopNameCtrl,
                          focusNode: shopFocusNode,
                          displayStringForOption: (s) => s.shopName,
                          optionsBuilder: (TextEditingValue textEditingValue) async {
                            final q = textEditingValue.text.trim().toLowerCase();
                            if (q.isEmpty) {
                              return initialShops;
                            }
                            final localMatches = initialShops.where((s) =>
                                s.shopName.toLowerCase().contains(q) ||
                                s.clientPhone.toLowerCase().contains(q) ||
                                s.address.toLowerCase().contains(q));
                            if (initialShops.length < 100) {
                              return localMatches;
                            }
                            return await attP.fetchFieldShops(search: q, forAutocomplete: true);
                          },
                          onSelected: (FieldShopModel selected) {
                            setDlgState(() {
                              selectedShop = selected;
                              shopNameCtrl.text = selected.shopName;
                              if (selected.contactPerson.isNotEmpty) {
                                contactPersonCtrl.text = selected.contactPerson;
                              }
                              if (selected.clientPhone.isNotEmpty) {
                                phoneCtrl.text = selected.clientPhone;
                              }
                              phoneMatchShop = null;
                              errMsg = null;
                              locationMismatchMeters = computeMismatchMeters(selected);
                            });
                            shopFocusNode.unfocus();
                          },
                          fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                            return TextField(
                              controller: controller,
                              focusNode: focusNode,
                              onChanged: (val) => setDlgState(() {
                                errMsg = null;
                                if (selectedShop != null &&
                                    val.trim().toLowerCase() != selectedShop!.shopName.trim().toLowerCase()) {
                                  selectedShop = null;
                                }
                                final exact = selectedShop ?? findByExactName(val);
                                locationMismatchMeters = computeMismatchMeters(exact);
                              }),
                              style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
                              decoration: InputDecoration(
                                labelText: 'Client / Site / Shop Name *',
                                hintText: 'Search or enter client, site, or shop...',
                                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                                suffixIcon: controller.text.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.clear_rounded, size: 16, color: Color(0xFF64748B)),
                                        onPressed: () {
                                          controller.clear();
                                          setDlgState(() {
                                            selectedShop = null;
                                            locationMismatchMeters = null;
                                            errMsg = null;
                                          });
                                        },
                                      )
                                    : const Icon(Icons.arrow_drop_down_rounded, color: Color(0xFF64748B)),
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            );
                          },
                          optionsViewBuilder: (context, onSelected, options) {
                            return Align(
                              alignment: Alignment.topLeft,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Material(
                                  elevation: 8,
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  shadowColor: Colors.black.withValues(alpha: 0.16),
                                  child: Container(
                                    width: fieldConstraints.maxWidth,
                                    constraints: const BoxConstraints(maxHeight: 220),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFCBD5E1)),
                                    ),
                                    child: ListView.separated(
                                      padding: const EdgeInsets.symmetric(vertical: 4),
                                      shrinkWrap: true,
                                      itemCount: options.length,
                                      separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                                      itemBuilder: (_, index) {
                                        final s = options.elementAt(index);
                                        return InkWell(
                                          onTap: () => onSelected(s),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                            child: Row(
                                              children: [
                                                const Icon(Icons.storefront_outlined, size: 16, color: Color(0xFF2563EB)),
                                                const SizedBox(width: 9),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Text(
                                                        s.shopName,
                                                        style: GoogleFonts.inter(
                                                          fontSize: 12.5,
                                                          fontWeight: FontWeight.w700,
                                                          color: const Color(0xFF0F172A),
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                      if (s.clientPhone.isNotEmpty || s.address.isNotEmpty)
                                                        Text(
                                                          [
                                                            if (s.clientPhone.isNotEmpty) s.clientPhone,
                                                            if (s.address.isNotEmpty) s.address,
                                                          ].join(' • '),
                                                          style: GoogleFonts.inter(
                                                            fontSize: 10.5,
                                                            color: const Color(0xFF64748B),
                                                          ),
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                    if (!isCheckOut && locationMismatchMeters != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFCA5A5)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.location_off_rounded, size: 17, color: Color(0xFFDC2626)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Location Mismatch (${formatDistanceLabel(locationMismatchMeters!)} away)',
                                        style: GoogleFonts.inter(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: const Color(0xFF991B1B),
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'You are outside the 200m radius of this saved client. Check-in is blocked here. If this is a new client or different branch, save it as a new client.',
                                        style: GoogleFonts.inter(
                                          fontSize: 11,
                                          color: const Color(0xFFB91C1C),
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF991B1B),
                                  side: const BorderSide(color: Color(0xFFF87171)),
                                  backgroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                icon: const Icon(Icons.add_business_rounded, size: 14),
                                label: Text(
                                  'Save as New Client',
                                  style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                                onPressed: () {
                                  setDlgState(() {
                                    selectedShop = null;
                                    locationMismatchMeters = null;
                                    shopNameCtrl.clear();
                                    addressCtrl.clear();
                                    errMsg = null;
                                  });
                                  shopFocusNode.requestFocus();
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: contactPersonCtrl,
                      style: GoogleFonts.inter(fontSize: 13),
                      decoration: InputDecoration(
                        labelText: 'Contact Person (Optional)',
                        hintText: 'e.g. Store manager or owner name',
                        prefixIcon: const Icon(Icons.person_outline_rounded, size: 18),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      onChanged: (val) {
                        final matched = findByPhone(val);
                        setDlgState(() {
                          // Only show banner if matched shop differs from what's already filled
                          if (matched != null &&
                              matched.shopName.trim().toLowerCase() != shopNameCtrl.text.trim().toLowerCase()) {
                            phoneMatchShop = matched;
                          } else {
                            phoneMatchShop = null;
                          }
                        });
                      },
                      style: GoogleFonts.inter(fontSize: 13),
                      decoration: InputDecoration(
                        labelText: 'Client Phone Number',
                        hintText: 'e.g. +974 5555 1234',
                        prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    if (phoneMatchShop != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF93C5FD)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.info_outline_rounded, size: 16, color: Color(0xFF2563EB)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Existing client found: ${phoneMatchShop!.shopName}',
                                    style: GoogleFonts.inter(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF1E3A8A),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (phoneMatchShop!.contactPerson.isNotEmpty || phoneMatchShop!.address.isNotEmpty)
                                    Text(
                                      [
                                        if (phoneMatchShop!.contactPerson.isNotEmpty) 'Contact: ${phoneMatchShop!.contactPerson}',
                                        if (phoneMatchShop!.address.isNotEmpty) phoneMatchShop!.address,
                                      ].join(' • '),
                                      style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFF3B82F6)),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              style: TextButton.styleFrom(
                                backgroundColor: const Color(0xFF2563EB),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                              ),
                              onPressed: () {
                                final m = phoneMatchShop!;
                                setDlgState(() {
                                  selectedShop = m;
                                  shopNameCtrl.text = m.shopName;
                                  if (m.contactPerson.isNotEmpty) contactPersonCtrl.text = m.contactPerson;
                                  if (m.clientPhone.isNotEmpty) phoneCtrl.text = m.clientPhone;
                                  phoneMatchShop = null;
                                  errMsg = null;
                                  locationMismatchMeters = computeMismatchMeters(m);
                                });
                              },
                              child: Text('Auto-Fill', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: addressCtrl,
                      readOnly: true,
                      maxLines: 2,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0F172A),
                      ),
                      decoration: InputDecoration(
                        labelText: 'Live GPS Location (Auto-Detected)',
                        hintText: isResolvingAddress
                            ? 'Detecting live GPS address...'
                            : 'Live GPS location',
                        filled: true,
                        fillColor: const Color(0xFFF0F9FF),
                        prefixIcon: isResolvingAddress
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            : const Icon(Icons.gps_fixed_rounded, size: 18, color: Color(0xFF059669)),
                        suffixIcon: const Tooltip(
                          message: 'Auto-detected from live GPS (read-only)',
                          child: Icon(Icons.lock_outline_rounded, size: 15, color: Color(0xFF64748B)),
                        ),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFFBAE6FD)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFFBAE6FD)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFF38BDF8)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteCtrl,
                      maxLines: 2,
                      onChanged: (_) => setDlgState(() => errMsg = null),
                      style: GoogleFonts.inter(fontSize: 12.5),
                      decoration: InputDecoration(
                        labelText: 'Visit Notes / Remarks (Optional)',
                        hintText: isCheckOut
                            ? 'e.g. Meeting completed, quotation requested, follow-up next week...'
                            : 'e.g. First visit, site inspection, client demo...',
                        prefixIcon: const Icon(Icons.notes_rounded, size: 18),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    if (errMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(errMsg!, style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w600, color: const Color(0xFFDC2626))),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: Text('Cancel', style: GoogleFonts.inter(color: const Color(0xFF64748B), fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isCheckOut ? AppColors.neonCoral : const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: Icon(isCheckOut ? Icons.logout_rounded : Icons.login_rounded, size: 17),
                          label: Text(
                            isCheckOut ? 'Confirm Visit Out' : 'Confirm Visit In',
                            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          onPressed: (submitted || (!isCheckOut && locationMismatchMeters != null))
                              ? null
                              : () {
                                  if (shopNameCtrl.text.trim().isEmpty) {
                                    setDlgState(() => errMsg = 'Please enter the client, site, or shop name.');
                                    return;
                                  }
                                  setDlgState(() => submitted = true);
                                  Navigator.pop(ctx, {
                                    'field_shop_id': selectedShop?.id ?? '',
                                    'shop_name': shopNameCtrl.text.trim(),
                                    'contact_person': contactPersonCtrl.text.trim(),
                                    'client_phone': phoneCtrl.text.trim(),
                                    'address': addressCtrl.text.trim(),
                                    'notes': noteCtrl.text.trim(),
                                  });
                                },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    Future.delayed(const Duration(milliseconds: 300), () {
      shopFocusNode.dispose();
      shopNameCtrl.dispose();
      contactPersonCtrl.dispose();
      phoneCtrl.dispose();
      addressCtrl.dispose();
      noteCtrl.dispose();
    });
    return result;
  }

  Future<void> _handlePunchIn(bool isFieldStaff) async {
    if (_isPunchBusy) return;
    setState(() => _isPunchBusy = true);
    try {
      await _runPunchIn(isFieldStaff);
    } finally {
      if (mounted) setState(() => _isPunchBusy = false);
    }
  }

  Future<void> _runPunchIn(bool isFieldStaff) async {
    // Always acquire a fresh high-precision GPS fix before check-in
    await _detectLocation();
    if (!mounted) return;

    if (_currentPosition == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_gpsError ?? 'Live GPS location is required to punch in. Please enable GPS.'),
          backgroundColor: AppColors.neonCoral,
        ),
      );
      return;
    }

    if (_currentPosition!.isMocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mock / spoofed GPS detected. Please disable fake GPS apps to check in.'),
          backgroundColor: AppColors.neonCoral,
        ),
      );
      return;
    }

    // Strict geofence validation for office employees (cannot check in outside radius)
    if (!isFieldStaff && !_isInsideGeofence && _closestBranch != null) {
      final distStr = '${_distanceToClosestBranchMeters?.toStringAsFixed(0) ?? '?'} m';
      final allowedRadiusStr = '${_closestBranch!.radiusMeters > 0 ? _closestBranch!.radiusMeters : 100} m';

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.location_off_rounded, color: Color(0xFFDC2626), size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Outside Location Radius',
                  style: GoogleFonts.inter(color: const Color(0xFF0F172A), fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You are currently $distStr away from "${_closestBranch!.name}".',
                style: GoogleFonts.inter(color: const Color(0xFF0F172A), fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Text(
                'Check-in is strictly allowed only within the $allowedRadiusStr office perimeter. Please move inside the allowed radius and refresh GPS.',
                style: GoogleFonts.inter(color: const Color(0xFF475569), fontSize: 12.5, height: 1.45),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.neonCyan,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.my_location_rounded, size: 16),
              label: const Text('Refresh GPS'),
              onPressed: () async {
                Navigator.pop(ctx);
                await _detectLocation();
              },
            ),
          ],
        ),
      );
      return;
    }

    if (!mounted) return;

    final attP = context.read<AttendanceProvider>();
    final String addressLabel = isFieldStaff
        ? ''
        : (_closestBranch != null ? '${_closestBranch!.name} Perimeter' : 'Live GPS Check-in');

    final ok = await attP.checkIn(
      latitude: _currentPosition!.latitude,
      longitude: _currentPosition!.longitude,
      address: addressLabel,
      accuracy: _currentPosition!.accuracy,
      isMocked: _currentPosition!.isMocked,
    );

    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isFieldStaff
              ? 'Attendance Check-In recorded! You can now tap "Visit In" at client locations.'
              : 'Attendance Check-In recorded! Shift started.'),
          backgroundColor: AppColors.success,
        ),
      );
      await attP.fetchTodayStatus();
      if (mounted) {
        context.read<DashboardProvider>().fetchTelecallerDashboard();
      }
      widget.onAttendanceChanged?.call();
    } else if (attP.errorMessage != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(attP.errorMessage!), backgroundColor: AppColors.neonCoral),
      );
    }
  }

  Future<void> _handleVisitIn() async {
    if (_isPunchBusy) return;
    setState(() => _isPunchBusy = true);
    try {
      await _detectLocation();
      if (!mounted) return;
      if (_currentPosition == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_gpsError ?? 'Live GPS location is required for Field Visit In.'),
            backgroundColor: AppColors.neonCoral,
          ),
        );
        return;
      }
      if (_currentPosition!.isMocked) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Mock / spoofed GPS detected. Please disable fake GPS apps.'),
            backgroundColor: AppColors.neonCoral,
          ),
        );
        return;
      }
      final shopData = await _showFieldShopPopup(isCheckOut: false);
      if (shopData == null || !mounted) return;
      final attP = context.read<AttendanceProvider>();
      final ok = await attP.recordFieldVisit(
        placeName: shopData['shop_name'] ?? '',
        fieldShopId: shopData['field_shop_id'] ?? '',
        contactPerson: shopData['contact_person'] ?? '',
        clientPhone: shopData['client_phone'] ?? '',
        latitude: _currentPosition!.latitude,
        longitude: _currentPosition!.longitude,
        address: shopData['address'] ?? '',
        remarks: shopData['notes'] ?? '',
        accuracy: _currentPosition!.accuracy,
        isMocked: _currentPosition!.isMocked,
      );
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Visit In recorded at "${shopData['shop_name']}"!'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
        context.read<DashboardProvider>().fetchTelecallerDashboard();
        widget.onAttendanceChanged?.call();
      } else if (attP.errorMessage != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(attP.errorMessage!), backgroundColor: AppColors.neonCoral),
        );
      }
    } finally {
      if (mounted) setState(() => _isPunchBusy = false);
    }
  }

  Future<void> _handleVisitOut() async {
    if (_isPunchBusy) return;
    setState(() => _isPunchBusy = true);
    try {
      await _detectLocation();
      if (!mounted) return;
      final attP = context.read<AttendanceProvider>();
      final activeVisit = attP.activeFieldVisit;
      if (activeVisit == null) return;

      final noteCtrl = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.logout_rounded, color: AppColors.neonCoral, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Field Visit Out',
                  style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                ),
                child: Text(
                  'Client / Site: ${activeVisit.placeName}',
                  style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w700, color: const Color(0xFF0369A1)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                maxLines: 3,
                style: GoogleFonts.inter(fontSize: 12.5),
                decoration: InputDecoration(
                  labelText: 'Visit Out Notes / Outcome (Optional)',
                  hintText: 'e.g. Demo completed, quotation requested, follow-up next week...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  isDense: true,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.neonCoral,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.logout_rounded, size: 16),
              label: const Text('Confirm Visit Out'),
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ],
        ),
      );
      final outRemarks = noteCtrl.text.trim();
      noteCtrl.dispose();

      if (confirmed != true || !mounted) return;
      final ok = await attP.checkOutFieldVisit(
        latitude: _currentPosition?.latitude,
        longitude: _currentPosition?.longitude,
        remarks: outRemarks,
      );
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Visit Out completed for "${activeVisit.placeName}"!'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
        context.read<DashboardProvider>().fetchTelecallerDashboard();
        widget.onAttendanceChanged?.call();
      } else if (attP.errorMessage != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(attP.errorMessage!), backgroundColor: AppColors.neonCoral),
        );
      }
    } finally {
      if (mounted) setState(() => _isPunchBusy = false);
    }
  }

  Future<void> _handlePunchOut() async {
    if (_isPunchBusy) return;
    setState(() => _isPunchBusy = true);
    try {
      await _runPunchOut();
    } finally {
      if (mounted) setState(() => _isPunchBusy = false);
    }
  }

  Future<void> _runPunchOut() async {
    if (_currentPosition == null) {
      await _detectLocation();
    }
    if (!mounted) return;

    final attP = context.read<AttendanceProvider>();
    final now = DateTime.now();
    bool isEarlyCheckout = false;
    final endStr = attP.shiftEndTime ?? '18:00:00';
    final parts = endStr.split(':');
    if (parts.length >= 2) {
      final endH = int.tryParse(parts[0]) ?? 18;
      final endM = int.tryParse(parts[1]) ?? 0;
      final shiftEndToday = DateTime(now.year, now.month, now.day, endH, endM);
      isEarlyCheckout = now.isBefore(shiftEndToday);
    }

    String shopName = '';
    String contactPerson = '';
    String clientPhone = '';
    String outAddress = attP.isFieldStaff
        ? ''
        : (_closestBranch != null ? '${_closestBranch!.name} Perimeter' : 'Live GPS Check-out');
    String outNotes = '';

    if (attP.isFieldStaff) {
      final activeVisit = attP.activeFieldVisit;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.logout_rounded, color: AppColors.neonCoral, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Confirm Attendance Check Out?',
                  style: GoogleFonts.inter(color: const Color(0xFF0F172A), fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ],
          ),
          content: Text(
            activeVisit != null
                ? 'You have an active Field Visit at "${activeVisit.placeName}". Ending your Attendance shift will also close that visit.'
                : 'Are you sure you want to end your daily Attendance shift?',
            style: GoogleFonts.inter(color: const Color(0xFF475569), fontSize: 13, height: 1.4),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.neonCoral,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Check Out'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    } else {
      final reasonCtrl = TextEditingController();
      String? dialogError;

      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlgState) => AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                const Icon(Icons.logout_rounded, color: AppColors.neonCoral, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isEarlyCheckout ? 'Early Check Out — Reason Required' : 'Confirm Check Out?',
                    style: GoogleFonts.inter(color: const Color(0xFF0F172A), fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isEarlyCheckout
                      ? 'You are checking out before office shift end time ($endStr). Please enter your reason (e.g. outside client visit, break, personal work).'
                      : 'Are you sure you want to check out? You can check in again later today if you return.',
                  style: GoogleFonts.inter(color: const Color(0xFF475569), fontSize: 13, height: 1.4),
                ),
                if (isEarlyCheckout) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: reasonCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Checkout Reason *',
                      hintText: 'Why are you checking out early?',
                      errorText: dialogError,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      isDense: true,
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.neonCoral,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () {
                  if (isEarlyCheckout && reasonCtrl.text.trim().isEmpty) {
                    setDlgState(() => dialogError = 'Please enter a reason');
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                child: const Text('Confirm Check Out', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      );
      outNotes = reasonCtrl.text.trim();
      reasonCtrl.dispose();
      if (confirm != true || !mounted) return;
    }

    final ok = await attP.checkOut(
      latitude: _currentPosition?.latitude,
      longitude: _currentPosition?.longitude,
      address: outAddress,
      shopName: shopName,
      contactPerson: contactPerson,
      clientPhone: clientPhone,
      notes: outNotes,
    );
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Checked out successfully!'),
          backgroundColor: AppColors.success,
        ),
      );
      await attP.fetchTodayStatus();
      widget.onAttendanceChanged?.call();
    } else if (attP.errorMessage != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(attP.errorMessage!), backgroundColor: AppColors.neonCoral),
      );
    }
    return;
  }

  @override
  Widget build(BuildContext context) {
    final attP = context.watch<AttendanceProvider>();
    final today = attP.todayAttendance;
    final isCheckedIn = attP.isCheckedIn;
    final isCheckedOut = attP.isCheckedOut;
    final isFieldStaff = attP.isFieldStaff;

    final timeStr = DateFormat('hh:mm:ss a').format(_currentTime);

    return GlassCard(
      blur: 20,
      opacity: 0.16,
      borderRadius: BorderRadius.circular(20),
      borderColor: isCheckedIn && !isCheckedOut
          ? const Color(0xFF10B981).withValues(alpha: 0.4)
          : AppColors.glassBorderHighlight,
      padding: EdgeInsets.all(widget.compact ? 14 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Bar: Stepz Attendance Brand & Real-time Clock
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: isCheckedIn && !isCheckedOut
                            ? AppColors.emeraldGradient
                            : AppColors.primaryGradient,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: (isCheckedIn && !isCheckedOut ? const Color(0xFF10B981) : AppColors.neonViolet)
                                .withValues(alpha: 0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Icon(
                        isCheckedIn && !isCheckedOut
                            ? Icons.fingerprint_rounded
                            : Icons.how_to_reg_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Smart Attendance',
                            style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF0F172A)
                              
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            isFieldStaff
                                ? 'Field Staff Track Mode'
                                : (_closestBranch != null
                                    ? 'Office Geofence (${_closestBranch!.radiusMeters > 0 ? _closestBranch!.radiusMeters : 100}m Perimeter)'
                                    : 'Live GPS Attendance'),
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFF64748B),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    timeStr,
                    style: GoogleFonts.robotoMono(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF0F172A),
                      letterSpacing: -0.5,
                    ),
                  ),
                  Text(
                    DateFormat('EEE, MMM d').format(_currentTime),
                    style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFF64748B)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Live GPS Detection & Geofence Proximity Status Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _isDetectingGps
                  ? Colors.white.withValues(alpha: 0.05)
                  : isFieldStaff
                      ? AppColors.neonCyan.withValues(alpha: 0.08)
                      : _isInsideGeofence
                          ? const Color(0xFF10B981).withValues(alpha: 0.08)
                          : const Color(0xFFF59E0B).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _isDetectingGps
                    ? AppColors.glassBorder
                    : isFieldStaff
                        ? AppColors.neonCyan.withValues(alpha: 0.3)
                        : _isInsideGeofence
                            ? const Color(0xFF10B981).withValues(alpha: 0.35)
                            : const Color(0xFFF59E0B).withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                if (_isDetectingGps) ...[
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.neonCyan),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Detecting live device GPS coordinates...',
                      style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B), fontWeight: FontWeight.w500),
                    ),
                  ),
                ] else if (_gpsError != null) ...[
                  const Icon(Icons.location_off_rounded, color: AppColors.neonCoral, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _gpsError!,
                      style: GoogleFonts.inter(fontSize: 11, color: AppColors.neonCoral, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, size: 16, color: AppColors.neonCyan),
                    tooltip: 'Retry GPS Detection',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: _detectLocation,
                  ),
                ] else if (isFieldStaff) ...[
                  const Icon(Icons.directions_car_rounded, color: AppColors.neonCyan, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dynamic GPS Field Staff Mode Active',
                          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.neonCyan),
                        ),
                        if (_currentPosition != null)
                          Text(
                            'Live GPS: ${_currentPosition!.latitude.toStringAsFixed(4)}, ${_currentPosition!.longitude.toStringAsFixed(4)} (Accuracy: ±${_currentPosition!.accuracy.toStringAsFixed(0)}m)',
                            style: GoogleFonts.robotoMono(fontSize: 10, color: const Color(0xFF64748B)),
                          ),
                      ],
                    ),
                  ),
                ] else ...[
                  Icon(
                    _isInsideGeofence ? Icons.verified_rounded : Icons.warning_amber_rounded,
                    color: _isInsideGeofence ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _closestBranch == null
                              ? 'GPS Location Ready'
                              : (_isInsideGeofence
                                  ? 'Inside Office Geofence'
                                  : 'Outside Assigned Office Geofence'),
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _closestBranch == null
                                ? const Color(0xFF2563EB)
                                : (_isInsideGeofence ? const Color(0xFF10B981) : const Color(0xFFD97706)),
                          ),
                        ),
                        Text(
                          _closestBranch != null && _distanceToClosestBranchMeters != null
                              ? '${_distanceToClosestBranchMeters!.toStringAsFixed(0)}m from "${_closestBranch!.name}" (Max ${_closestBranch!.radiusMeters > 0 ? _closestBranch!.radiusMeters : 100}m${_currentPosition != null ? " · GPS ±${_currentPosition!.accuracy.toStringAsFixed(0)}m" : ""})'
                              : (_currentPosition != null
                                  ? 'No branch geofence configured · GPS ready (±${_currentPosition!.accuracy.toStringAsFixed(0)}m)'
                                  : 'No branch geofence configured'),
                          style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.my_location_rounded, size: 16, color: AppColors.neonCyan),
                    tooltip: 'Recalculate Proximity',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: _detectLocation,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Shift Status Details & Punch Button Action
          if (!isCheckedIn) ...[
            // Status: Not Checked In -> Show PUNCH IN
            Row(
              children: [
                Expanded(
                  child: (attP.isLoading || _isPunchBusy)
                      ? const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)))
                      : GradientPrimaryButton(
                          text: 'Check In',
                          icon: Icons.fingerprint_rounded,
                          height: 40,
                          gradient: _isInsideGeofence || isFieldStaff
                              ? AppColors.primaryGradient
                              : const LinearGradient(colors: [Color(0xFF94A3B8), Color(0xFF64748B)]),
                          onPressed: () => _handlePunchIn(isFieldStaff),
                        ),
                ),
              ],
            ),
          ] else if (isCheckedIn && !isCheckedOut) ...[
            // Status: Checked In -> Show Status + PUNCH OUT
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFF10B981),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Punched In at ${today?.checkInTime != null ? DateFormat('hh:mm a').format(today!.checkInTime!.toLocal()) : '--:--'}',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedStatusBadge(
                          label: today?.status ?? 'PRESENT',
                          statusColor: today?.status == 'LATE'
                              ? const Color(0xFFF59E0B)
                              : today?.status == 'OUT_OF_FENCE'
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFF10B981),
                        ),
                        if (today?.matchedBranchName.isNotEmpty == true) ...[
                          const SizedBox(width: 8),
                          Text(
                            '• ${today!.matchedBranchName}',
                            style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B), fontWeight: FontWeight.w500),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                (attP.isLoading || _isPunchBusy)
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : GlassSecondaryButton(
                        text: 'Check Out',
                        icon: Icons.logout_rounded,
                        height: 38,
                        onPressed: _handlePunchOut,
                      ),
              ],
            ),
            if (isFieldStaff) ...[
              const SizedBox(height: 12),
              Builder(
                builder: (_) {
                  final activeVisit = attP.activeFieldVisit;
                  final visitCount = attP.todayVisits.length;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: activeVisit != null
                          ? const Color(0xFFF0FDF4)
                          : const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: activeVisit != null
                            ? const Color(0xFF86EFAC)
                            : const Color(0xFFBAE6FD),
                      ),
                    ),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              activeVisit != null ? Icons.storefront_rounded : Icons.location_on_outlined,
                              size: 18,
                              color: activeVisit != null ? const Color(0xFF059669) : const Color(0xFF0284C7),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  activeVisit != null
                                      ? 'In Visit: ${activeVisit.placeName}'
                                      : 'Field Visits ($visitCount today)',
                                  style: GoogleFonts.inter(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF0F172A),
                                  ),
                                ),
                                Text(
                                  activeVisit != null
                                      ? 'Visit In at ${activeVisit.visitedAt != null ? DateFormat('hh:mm a').format(activeVisit.visitedAt!.toLocal()) : '--:--'}'
                                      : 'Tap "Visit In" when you arrive at a client or site',
                                  style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF475569)),
                                ),
                              ],
                            ),
                          ],
                        ),
                        SizedBox(
                          height: 36,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: activeVisit != null
                                  ? AppColors.neonCoral
                                  : const Color(0xFF0284C7),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                            ),
                            onPressed: (attP.isLoading || _isPunchBusy)
                                ? null
                                : (activeVisit != null ? _handleVisitOut : _handleVisitIn),
                            icon: Icon(
                              activeVisit != null ? Icons.logout_rounded : Icons.login_rounded,
                              size: 16,
                            ),
                            label: Text(
                              activeVisit != null ? 'Visit Out' : 'Visit In',
                              style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ] else ...[
            // Status: Checked Out -> Show Today's Logged Hours + Allow Re-Check-In
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Last Checked Out (${attP.sessionsTodayCount} session${attP.sessionsTodayCount == 1 ? '' : 's'} today)',
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          'Total Logged Today: ${attP.totalHoursToday.toStringAsFixed(2)} hrs · Last: ${today?.checkOutTime != null ? DateFormat('hh:mm a').format(today!.checkOutTime!.toLocal()) : '--'}',
                          style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  (attP.isLoading || _isPunchBusy)
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                      : GradientPrimaryButton(
                          text: 'Check In',
                          icon: Icons.fingerprint_rounded,
                          height: 36,
                          gradient: _isInsideGeofence || isFieldStaff
                              ? AppColors.primaryGradient
                              : const LinearGradient(colors: [Color(0xFF94A3B8), Color(0xFF64748B)]),
                          onPressed: () => _handlePunchIn(isFieldStaff),
                        ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
