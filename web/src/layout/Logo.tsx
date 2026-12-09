import markUrl from "../assets/brand/mintyx-mark-128.png";

/** The Mintyx mark: one ribbon, sky blue into blossom pink, folded into an M that ends in a mint leaf (docs/brand). */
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
