import markUrl from "../assets/brand/mintyx-mark-128.png";

/** The Mintyx mark: a sky-blue leaf and a blossom-pink leaf folded into an M (docs/brand). */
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
