import { div, PathBuilder } from "gpui-kit";
import { h_flex } from "gpui-base";

// A terminal joins box characters at cell edges. GPUI shapes them as text,
// so draw rails and underlines at the measured column and row boundaries.
export function bands(row, ctx, selected, readable) {
  const [start, end] = row.gutter;
  const middle = row.s.slice(start, end);
  const ink = (fg, bg) => readable(fg, [selected ? ctx.t.selection : bg].filter(Boolean), ctx.t);
  const underline = (color) => div().absolute().bottom_0().left_0().right_0().h(1).bg(color);
  const code = (spans, number) => {
    const cells = spans.map(([text, fg, bg]) => div().flex_none().h_full().flex().items_center()
      .when(Boolean(bg) && !selected, (e) => e.bg(bg))
      .when(Boolean(fg), (e) => e.text_color(ink(fg, bg)))
      .child(text.replace(/ /g, "\u00a0")));
    return div().relative().flex_1().min_w(0).h_full().overflow_hidden()
      .child(h_flex().absolute().top_0().bottom_0().left(-ctx.offsetX).children(cells))
      .when(Boolean(number[3]), (e) => e.child(underline(number[1])));
  };

  let x = 0;
  const cells = middle.map(([text, fg, bg, under], i) => {
    const left = Math.round(x);
    x += text.length * ctx.col;
    const width = Math.round(x) - left;
    const cell = div().absolute().top_0().bottom_0().left(left).w(width)
      .when(Boolean(bg) && !selected, (e) => e.bg(bg));
    if (text === "▁") {
      // The next rail can start on the following row, in the adjacent cell.
      const half = Math.ceil(width / 2);
      const before = middle[i - 1][0], after = middle[i + 1][0];
      return cell.child(underline(fg).left(before === "▁" ? 0 : -half).right(after === "▁" ? 0 : -half));
    }
    if (/^[◥◤◢◣]$/.test(text)) {
      const leftCorner = text === "◤" || text === "◣";
      const topCorner = text === "◤" || text === "◥";
      const edge = topCorner ? "0%" : "100%";
      const wedge = PathBuilder.fill().move_to("0%", edge).line_to("100%", edge)
        .line_to(leftCorner ? "0%" : "100%", topCorner ? "100%" : "0%").close().build();
      return cell.child(globalThis.window.paint_path(wedge, fg).absolute().inset_0());
    }
    if (text === "│") cell.child(div().absolute().top_0().bottom_0().left(Math.floor(width / 2)).w(1).bg(fg));
    else if (text.trim()) cell.flex().items_center().text_color(ink(fg, bg)).child(text.replace(/ /g, "\u00a0"));
    if (under) cell.child(underline(fg));
    return cell;
  });
  return h_flex().absolute().inset_0()
    .child(code(row.s.slice(0, start), middle[1]))
    .child(div().relative().flex_none().h_full().w(Math.round(x)).children(cells))
    .child(code(row.s.slice(end), middle.at(-2)));
}
