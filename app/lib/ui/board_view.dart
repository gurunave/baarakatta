import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../game/board.dart';
import '../game/rules.dart';
import 'theme.dart';

/// The 7x7 board with its pieces. It is drawn rotated so that the local
/// player's home edge is at the bottom of the screen.
class BoardView extends StatelessWidget {
  final GameController controller;
  const BoardView({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final g = c.game!;
    return LayoutBuilder(
      builder: (context, box) {
        final side = math.min(box.maxWidth, box.maxHeight);
        final u = side / boardSize;
        final geo = _Geometry(c.rotation, u);
        final seat = c.mySeat;
        final showMoves = c.isMyTurn && g.phase == 'move' && c.selectedValue != null && seat != null;
        final moves = showMoves ? movesFor(g, seat, c.selectedValue!) : const <Move>[];
        final layout = _layoutPieces(g, geo);
        return Center(
          child: SizedBox(
            width: side,
            height: side,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => c.tapCell(geo.cellAt(d.localPosition)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(u * .12),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _BoardPainter(
                          geo: geo,
                          seats: g.seats,
                          sources: {
                            if (seat != null)
                              for (final m in moves) cellOf(seat, m.from),
                          },
                          selected: c.selectedFrom,
                          targets: {
                            if (seat != null && c.selectedFrom != null)
                              for (final m in moves)
                                if (cellOf(seat, m.from) == c.selectedFrom) m.cell: m.capture,
                          },
                        ),
                      ),
                    ),
                    for (final p in layout.pieces)
                      AnimatedPositioned(
                        key: ValueKey('piece-${p.seat}-${p.pieceId}'),
                        duration: const Duration(milliseconds: 380),
                        curve: Curves.easeInOutCubic,
                        left: p.centre.dx - p.radius,
                        top: p.centre.dy - p.radius,
                        width: p.radius * 2,
                        height: p.radius * 2,
                        child: IgnorePointer(
                          child: _Piece(color: seatColors[p.seat], done: p.done),
                        ),
                      ),
                    for (final b in layout.badges)
                      Positioned(
                        left: b.centre.dx - u * .15,
                        top: b.centre.dy - u * .15,
                        width: u * .3,
                        height: u * .3,
                        child: IgnorePointer(
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(color: const Color(0xFF1B1614), width: math.max(1, u * .025)),
                            ),
                            child: Text(
                              '${b.count}',
                              style: TextStyle(
                                color: const Color(0xFF1B1614),
                                fontSize: u * .19,
                                fontWeight: FontWeight.w800,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Maps board coordinates (x = column, y = row, in cells) to pixels.
class _Geometry {
  final int quarterTurns;
  final double u;
  const _Geometry(this.quarterTurns, this.u);

  Offset toScreen(double x, double y) {
    for (var i = 0; i < quarterTurns % 4; i++) {
      final nx = boardSize - y;
      y = x;
      x = nx;
    }
    return Offset(x * u, y * u);
  }

  Offset centreOf(Cell cell) => toScreen(cell.c + .5, cell.r + .5);

  Cell cellAt(Offset p) {
    var x = p.dx / u;
    var y = p.dy / u;
    for (var i = 0; i < quarterTurns % 4; i++) {
      final nx = y;
      y = boardSize - x;
      x = nx;
    }
    return Cell(y.floor().clamp(0, boardSize - 1), x.floor().clamp(0, boardSize - 1));
  }
}

class _PiecePlacement {
  final int seat;
  final int pieceId;
  final Offset centre;
  final double radius;
  final bool done;
  const _PiecePlacement(this.seat, this.pieceId, this.centre, this.radius, this.done);
}

class _Badge {
  final Offset centre;
  final int count;
  const _Badge(this.centre, this.count);
}

class _Layout {
  final List<_PiecePlacement> pieces;
  final List<_Badge> badges;
  const _Layout(this.pieces, this.badges);
}

const _groupOffsets = <int, List<Offset>>{
  1: [Offset.zero],
  2: [Offset(-.2, .05), Offset(.2, .05)],
  3: [Offset(-.2, -.16), Offset(.2, -.16), Offset(0, .2)],
  4: [Offset(-.2, -.2), Offset(.2, -.2), Offset(-.2, .2), Offset(.2, .2)],
};

// Pieces sharing a cell are grouped by owner; each group is a small stack with
// a count badge. Offsets are applied in screen space, so stacks look the same
// whichever way the board is turned.
_Layout _layoutPieces(GameState g, _Geometry geo) {
  final byCell = <Cell, Map<int, List<int>>>{};
  for (final seat in g.seats) {
    final list = g.pieces[seat]!;
    for (var id = 0; id < list.length; id++) {
      byCell.putIfAbsent(cellOf(seat, list[id]), () => {}).putIfAbsent(seat, () => []).add(id);
    }
  }
  final u = geo.u;
  final pieces = <_PiecePlacement>[];
  final badges = <_Badge>[];
  const step = Offset(.045, -.045);
  for (final entry in byCell.entries) {
    final groups = entry.value;
    final scale = groups.length == 1 ? 1.0 : .62;
    final offsets = _groupOffsets[math.min(groups.length, 4)]!;
    final base = geo.centreOf(entry.key);
    var gi = 0;
    for (final group in groups.entries) {
      final centre = base + offsets[gi++] * u;
      final ids = group.value;
      for (var i = 0; i < ids.length; i++) {
        final k = math.min(i, 3);
        pieces.add(
          _PiecePlacement(
            group.key,
            ids[i],
            centre + step * (k * u),
            .3 * u * scale,
            g.pieces[group.key]![ids[i]] == finalIndex,
          ),
        );
      }
      if (ids.length > 1) {
        final k = math.min(ids.length - 1, 3);
        badges.add(_Badge(centre + step * (k * u) + Offset(.24, -.24) * (scale * u), ids.length));
      }
    }
  }
  return _Layout(pieces, badges);
}

class _Piece extends StatelessWidget {
  final Color color;
  final bool done;
  const _Piece({required this.color, required this.done});

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: done ? .6 : 1,
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-.35, -.4),
          radius: .9,
          colors: [Color.lerp(color, Colors.white, .45)!, color, Color.lerp(color, Colors.black, .25)!],
          stops: const [0, .45, 1],
        ),
        border: Border.all(color: const Color(0x8C000000), width: 1),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 3, offset: Offset(0, 1.5))],
      ),
    ),
  );
}

class _BoardPainter extends CustomPainter {
  final _Geometry geo;
  final List<int> seats;
  final Set<Cell> sources;
  final Cell? selected;
  final Map<Cell, bool> targets; // cell -> is a capture

  _BoardPainter({
    required this.geo,
    required this.seats,
    required this.sources,
    required this.selected,
    required this.targets,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final u = geo.u;
    canvas.drawRect(Offset.zero & size, Paint()..color = Bk.board);

    Rect rectOf(Cell cell) => Rect.fromCenter(center: geo.centreOf(cell), width: u, height: u);

    final safeFill = Paint()..color = Bk.boardSafe;
    final cross = Paint()
      ..color = Bk.boardLine
      ..strokeWidth = u * .045
      ..strokeCap = StrokeCap.round;
    for (var r = 0; r < boardSize; r++) {
      for (var c = 0; c < boardSize; c++) {
        if (!isSafe(r, c)) continue;
        final rect = rectOf(Cell(r, c));
        canvas.drawRect(rect, safeFill);
      }
    }
    for (final seat in seats) {
      canvas.drawRect(rectOf(homeCell(seat)), Paint()..color = seatColors[seat].withValues(alpha: .3));
    }
    for (var r = 0; r < boardSize; r++) {
      for (var c = 0; c < boardSize; c++) {
        if (!isSafe(r, c)) continue;
        final rect = rectOf(Cell(r, c)).deflate(u * .15);
        canvas.drawLine(rect.topLeft, rect.bottomRight, cross);
        canvas.drawLine(rect.topRight, rect.bottomLeft, cross);
      }
    }

    final grid = Paint()
      ..color = Bk.boardLine
      ..strokeWidth = u * .03;
    for (var i = 0; i <= boardSize; i++) {
      canvas.drawLine(Offset(i * u, 0), Offset(i * u, size.height), grid);
      canvas.drawLine(Offset(0, i * u), Offset(size.width, i * u), grid);
    }
    canvas.drawCircle(geo.toScreen(3.5, 3.5), u * .12, Paint()..color = Bk.boardLine.withValues(alpha: .55));

    // A chevron beside each home, showing which way that player sets off.
    final arrow = Paint()
      ..color = Bk.boardLine.withValues(alpha: .5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * .05
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final seat in seats) {
      final from = cellOf(seat, 1);
      final to = cellOf(seat, 2);
      final mx = (from.c + to.c) / 2 + .5, my = (from.r + to.r) / 2 + .5;
      final dx = (to.c - from.c).sign.toDouble(), dy = (to.r - from.r).sign.toDouble();
      final px = -dy, py = dx;
      final a = geo.toScreen(mx - dx * .25 + px * .18, my - dy * .25 + py * .18);
      final b = geo.toScreen(mx + dx * .25, my + dy * .25);
      final c = geo.toScreen(mx - dx * .25 - px * .18, my - dy * .25 - py * .18);
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(c.dx, c.dy),
        arrow,
      );
    }

    // Pieces that can use the selected throw, and where the chosen one may go.
    for (final cell in sources) {
      final sel = cell == selected;
      final centre = geo.centreOf(cell);
      if (sel) {
        canvas.drawCircle(centre, u * .44, Paint()..color = Bk.gold.withValues(alpha: .55));
      }
      canvas.drawCircle(
        centre,
        u * .44,
        Paint()
          ..color = sel ? const Color(0xFF8A5A00) : const Color(0xFFB97A00)
          ..style = PaintingStyle.stroke
          ..strokeWidth = u * (sel ? .1 : .07),
      );
    }
    for (final t in targets.entries) {
      final colour = t.value ? Bk.danger : const Color(0xFF1F8A4C);
      final rr = RRect.fromRectAndRadius(rectOf(t.key).deflate(u * .06), Radius.circular(u * .1));
      canvas.drawRRect(rr, Paint()..color = colour.withValues(alpha: .4));
      canvas.drawRRect(
        rr,
        Paint()
          ..color = colour
          ..style = PaintingStyle.stroke
          ..strokeWidth = u * .08,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BoardPainter old) => true;
}
