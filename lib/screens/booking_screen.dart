import 'package:flutter/material.dart';
import '../data/db_models.dart';
import '../data/db_service.dart';
import '../repositories/repository_failure.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../widgets/common.dart';
import '../widgets/flow_scaffold.dart';
import '../widgets/location_picker.dart';
import '../widgets/surfaces.dart';
import '../widgets/surgo_map.dart';
import '../widgets/surgo_notice.dart';

class BookingScreen extends StatefulWidget {
  const BookingScreen({
    super.key,
    this.forPassenger,
    this.contactNumber,
    this.requestChannel,
  });

  final String? forPassenger;
  final String? contactNumber;
  final String? requestChannel;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  bool _submitting = false;

  /// True while the full-screen picker is open. The booking map is removed
  /// from the tree so the picker's map is the only live WebGL surface.
  bool _picking = false;

  MapPoint? _focusPoint;
  int _focusRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppState.instance.refreshBookingRoute();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final db = DbService.instance;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => SbFlowScaffold(
        title: 'Find rider',
        stateKey: 'booking',
        sheetFraction: 0.6,
        map: _picking
            ? const ColoredBox(color: AppColors.bg)
            : SurgoMap(
                height: MediaQuery.sizeOf(context).height * 0.4,
                borderRadius: BorderRadius.zero,
                fallbackCenter:
                    state.bookingPickup ??
                    state.bookingDestination ??
                    db.mapConfig.defaultCenter,
                initialZoom: db.mapConfig.defaultZoom,
                showUserLocation: false,
                cameraPadding: const EdgeInsets.fromLTRB(24, 80, 24, 20),
                focusPoint: _focusPoint,
                focusZoom: 16.5,
                focusRevision: _focusRevision,
                routeIsEstimate: state.bookingRouting.route == null,
                route:
                    state.bookingRouting.route?.points ??
                    [
                      if (state.bookingPickup != null &&
                          state.bookingDestination != null) ...[
                        state.bookingPickup!,
                        state.bookingDestination!,
                      ],
                    ],
                markers: [
                  if (state.bookingPickup != null)
                    SurgoMapMarker(
                      id: 'pickup',
                      position: state.bookingPickup!,
                      icon: Icons.person_pin_circle_outlined,
                      title: 'Pickup',
                      subtitle: state.pickupLabel,
                    ),
                  if (state.bookingDestination != null)
                    SurgoMapMarker(
                      id: 'destination',
                      position: state.bookingDestination!,
                      icon: Icons.place_outlined,
                      title: 'Destination',
                      subtitle: state.destinationLabel,
                      color: const Color(0xFFFFB84D),
                    ),
                ],
              ),
        sheet: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                children: [
                  const Text(
                    'Where to today?',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  if (widget.forPassenger != null) ...[
                    Text(
                      'Passenger: ${widget.forPassenger}',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                    const SizedBox(height: 12),
                  ],
                  SbField(
                    label: 'Pickup',
                    value: state.pickupLabel,
                    leading: const _Dot(
                      color: AppColors.secondary,
                      square: false,
                    ),
                    onTap: () => _pickLocation(isPickup: true),
                  ),
                  const SizedBox(height: 8),
                  SbField(
                    label: 'Destination',
                    value: state.destinationLabel,
                    leading: const _Dot(color: Color(0xFFFFB84D), square: true),
                    onTap: () => _pickLocation(isPickup: false),
                  ),
                  const SizedBox(height: 16),
                  _priceBreakdown(state),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SbPrimaryButton(
                label: state.liveRideRequest == null
                    ? 'Find a Ride'
                    : 'View current request',
                foreground: Colors.white,
                icon: Icons.electric_rickshaw_rounded,
                feedback: _submitting
                    ? SbButtonFeedback.loading
                    : SbButtonFeedback.idle,
                onPressed:
                    _submitting ||
                        state.passengerRideLoading ||
                        (state.liveRideRequest == null &&
                            state.bookingRouting.loading)
                    ? null
                    : () => _submit(state),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickLocation({required bool isPickup}) async {
    final state = AppState.instance;
    setState(() => _picking = true);
    RideLocationChoice? picked;
    try {
      picked = await showRideLocationPicker(
        context,
        title: isPickup ? 'Set pickup location' : 'Set destination',
        initialPoint: isPickup ? state.bookingPickup : state.bookingDestination,
      );
    } catch (_) {
      picked = null;
    }
    if (!mounted) return;
    if (picked == null) {
      setState(() => _picking = false);
      return;
    }
    if (isPickup) {
      state.setPickup(
        picked.label,
        coordinates: picked.point,
        barangayName: picked.barangayName,
        purokName: picked.purokName,
      );
    } else {
      state.setDestination(
        picked.label,
        coordinates: picked.point,
        barangayName: picked.barangayName,
        purokName: picked.purokName,
      );
    }
    final point = picked.point;
    setState(() {
      _picking = false;
      if (point != null) {
        _focusPoint = point;
        _focusRevision++;
      }
    });
  }

  Future<void> _submit(AppState state) async {
    if (_submitting) return;
    if (state.liveRideRequest != null) {
      Navigator.pushReplacementNamed(context, '/matching');
      return;
    }
    if (state.bookingPickup == null || state.bookingDestination == null) {
      SurgoNotice.show(
        context,
        'Choose both the pickup and destination first.',
        tone: SbNoticeTone.warning,
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      if (state.usesHostedRideDispatch) {
        await state.createHostedRideRequest(
          forPassenger: widget.forPassenger,
          contactNumber: widget.contactNumber,
          requestChannel: widget.requestChannel,
        );
      } else {
        state.createRideRequest(
          forPassenger: widget.forPassenger,
          contactNumber: widget.contactNumber,
          requestChannel: widget.requestChannel,
        );
      }
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/matching');
    } on RepositoryFailure catch (failure) {
      if (!mounted) return;
      SurgoNotice.show(
        context,
        failure.message,
        tone: SbNoticeTone.warning,
        title: 'Request not sent',
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _priceBreakdown(AppState state) {
    final price = state.bookingPrice;
    final distance = price.distance;
    return SbTintedCard(
      tone: SbTone.ride,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SbToneIcon(
                tone: SbTone.ride,
                icon: Icons.route_outlined,
                size: 32,
                iconSize: 16,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Fare breakdown',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (state.bookingRouting.loading)
            const Text(
              'Finding road route…',
              style: TextStyle(color: AppColors.muted),
            ),
          if (state.bookingRouting.failure != null) ...[
            Text(
              'Road route unavailable. Showing a straight-line estimate. ${state.bookingRouting.failure!.message}',
              style: const TextStyle(color: AppColors.muted),
            ),
            TextButton(
              onPressed: () => state.refreshBookingRoute(retry: true),
              child: const Text('Retry road route'),
            ),
          ],
          if (state.bookingRouting.route != null)
            _PriceRow(
              label: 'Travel ETA',
              value: '${state.bookingTravelMinutes} min',
            ),
          _PriceRow(label: 'Provider fare', value: price.providerFareLabel),
          _PriceRow(
            label: state.bookingRouting.route == null
                ? 'Estimated distance'
                : 'Road distance',
            value: distance.label,
            note: distance.caveat,
          ),
          _PriceRow(label: 'SurGo platform fee', value: price.platformFeeLabel),
          const SizedBox(height: 6),
          const Divider(color: AppColors.border, height: 1),
          const SizedBox(height: 8),
          _PriceRow(
            label: 'Total customer payment',
            value: price.customerTotalLabel,
            bold: true,
          ),
        ],
      ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  final String label;
  final String value;
  final String? note;
  final bool bold;

  const _PriceRow({
    required this.label,
    required this.value,
    this.note,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                    color: bold ? AppColors.text : AppColors.muted,
                  ),
                ),
                if (note != null)
                  Text(
                    note!,
                    style: const TextStyle(
                      fontSize: 9.5,
                      color: AppColors.muted2,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: bold ? 14 : 12.5,
                fontWeight: FontWeight.w800,
                color: bold ? AppColors.yellow : AppColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  final bool square;
  const _Dot({required this.color, required this.square});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: color,
        shape: square ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: square ? BorderRadius.circular(2) : null,
      ),
    );
  }
}
