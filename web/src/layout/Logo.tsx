import markUrl from "../assets/brand/mintyx-mark-128.png";

/** The Mintyx mark: two ribbons, indigo and rose, folded into an M whose inner strokes cross as an X, for Xray (docs/brand). */
export function Logo({ size = 28 }: { size?: number }) {
  return (
    <img
      src={markUrl}
      width={size}
      height={size}
      alt=""
      draggable={false}
      style={{ display: "block", flex: "none" }}
    />
  );
}
