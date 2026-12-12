import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/enums.dart';
import '../models/shipment_event_model.dart';
import '../theme/app_theme.dart';

/// Maps each canonical ShipmentStatus stage to the EventType whose
/// timestamp/actor should be shown for that row, where one exists. A few
/// stages (OUT_FOR_DELIVERY, COMPLETED) have no dedicated on-chain event —
/// they're implied by the adjacent HUB_VERIFIED / CUSTOMER_CONFIRMED event
/// in the same transaction (see ARCHITECTURE.md section 6) — so those rows
/// show as done with no separate timestamp of their own.
const Map<ShipmentStatus, EventType?> _stageEvent = {
  ShipmentStatus.created: EventType.orderCreated,
  ShipmentStatus.manufacturerVerified: EventType.manufacturerVerified,
  ShipmentStatus.shipped: EventType.shipped,
  ShipmentStatus.receivedAtHub: EventType.hubReceived,
  ShipmentStatus.hubVerified: EventType.hubVerified,
  ShipmentStatus.outForDelivery: null,
  ShipmentStatus.delivered: EventType.delivered,
  ShipmentStatus.customerConfirmed: EventType.customerConfirmed,
  ShipmentStatus.completed: null,
};

/// The supply-chain timeline shown on shipment details screens (brief
/// sections 12 and 18): a checklist of every canonical stage, ticked off
/// as the shipment's current status passes each one.
class StatusTimeline extends StatelessWidget {
  const StatusTimeline({
    super.key,
    required this.currentStatus,
    required this.events,
  });

  final ShipmentStatus currentStatus;
  final List<ShipmentEventModel> events;

  @override
  Widget build(BuildContext context) {
    final stages = ShipmentStatus.values;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < stages.length; i++)
          _TimelineRow(
            stage: stages[i],
            isDone: stages[i].index <= currentStatus.index,
            isLast: i == stages.length - 1,
            matchingEvent: _findEvent(stages[i]),
            staggerIndex: i,
          ),
      ],
    );
  }

  ShipmentEventModel? _findEvent(ShipmentStatus stage) {
    final eventType = _stageEvent[stage];
    if (eventType == null) return null;
    for (final event in events) {
      if (event.eventType == eventType) return event;
    }
    return null;
  }
}

class _TimelineRow extends StatefulWidget {
  const _TimelineRow({
    required this.stage,
    required this.isDone,
    required this.isLast,
    required this.matchingEvent,
    required this.staggerIndex,
  });

  final ShipmentStatus stage;
  final bool isDone;
  final bool isLast;
  final ShipmentEventModel? matchingEvent;

  /// Row position within the timeline — drives a one-time staggered
  /// entrance delay. Because Flutter reuses this State across rebuilds
  /// (the timeline always renders the same fixed set of stages, just with
  /// updated isDone/matchingEvent), this animation plays once when the
  /// timeline first mounts and never replays on a data-only refresh.
  final int staggerIndex;

  @override
  State<_TimelineRow> createState() => _TimelineRowState();
}

class _TimelineRowState extends State<_TimelineRow> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  );
  late final Animation<double> _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(-0.06, 0),
    end: Offset.zero,
  ).animate(_fade);

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 60 * widget.staggerIndex), () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(position: _slide, child: _TimelineRowContent(row: widget)),
    );
  }
}

class _TimelineRowContent extends StatelessWidget {
  const _TimelineRowContent({required this.row});

  final _TimelineRow row;

  bool get isDone => row.isDone;
  bool get isLast => row.isLast;
  ShipmentStatus get stage => row.stage;
  ShipmentEventModel? get matchingEvent => row.matchingEvent;

  @override
  Widget build(BuildContext context) {
    final color = isDone ? AppColors.success : Colors.black38;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Icon(
                isDone ? Icons.check_circle : Icons.circle_outlined,
                color: color,
                size: 20,
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: isDone
                        ? AppColors.success.withValues(alpha: 0.4)
                        : Colors.black12,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stage.displayLabel,
                    style: TextStyle(
                      fontWeight: isDone ? FontWeight.w600 : FontWeight.w400,
                      color: isDone ? Colors.black87 : Colors.black45,
                    ),
                  ),
                  if (matchingEvent != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      '${DateFormat.yMMMd().add_jm().format(matchingEvent!.timestamp)} · '
                      '${matchingEvent!.actorName} (${matchingEvent!.actorRole.displayLabel})',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                    if (matchingEvent!.note != null &&
                        matchingEvent!.note!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          matchingEvent!.note!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    if (matchingEvent!.txHash != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: InkWell(
                          onTap: () => launchUrl(
                            Uri.parse(matchingEvent!.blockExplorerUrl ?? ''),
                            mode: LaunchMode.externalApplication,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.link,
                                size: 13,
                                color: AppColors.primaryBlue,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'View on Blockchain',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.primaryBlue,
                                  fontWeight: FontWeight.w600,
                                  decoration: TextDecoration.underline,
                                  decorationColor: AppColors.primaryBlue
                                      .withValues(alpha: 0.4),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
