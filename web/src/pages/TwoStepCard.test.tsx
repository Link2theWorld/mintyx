import { screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it } from "vitest";
import { LANG_KEY } from "../i18n/I18nProvider";
import { fakeApi } from "../test/fakeApi";
import { renderWithProviders } from "../test/render";
import { TwoStepCard } from "./TwoStepCard";

const secret = "JBSWY3DPEHPK3PXP";
const invalid = (field: string) => ({ status: 400, body: { error: { code: "invalid", message: "no", field } } });

describe("TwoStepCard", () => {
  it("shows the key as a QR code and turns on only with the password and a right code", async () => {
    localStorage.setItem(LANG_KEY, "en");
    let enabled = false;
    const calls = fakeApi({
      "GET /api/totp": () => ({ body: { enabled } }),
      "POST /api/totp/setup": { body: { secret, uri: `otpauth://totp/Mintyx:admin?secret=${secret}&issuer=Mintyx` } },
      "POST /api/totp/enable": (call) => {
        const b = call.body as { password: string; code: string };
        if (b.password !== "correct horse battery") return invalid("password");
        if (b.code !== "654321") return invalid("code");
        enabled = true;
        return { status: 204 };
      },
    });
    renderWithProviders(<TwoStepCard />);
    expect(await screen.findByText("Off")).toBeInTheDocument();
    await userEvent.click(screen.getByRole("button", { name: "Turn on two-step sign-in" }));
    expect(await screen.findByRole("img", { name: "QR code of the two-step key" })).toBeInTheDocument();
    expect(screen.getByText(secret)).toBeInTheDocument();

    const password = screen.getByLabelText("Current password");
    const code = screen.getByLabelText("Code");
    await userEvent.type(password, "wrong one!");
    await userEvent.type(code, "111111");
    await userEvent.click(screen.getByRole("button", { name: "Confirm" }));
    expect(await screen.findByText("The current password is wrong")).toBeInTheDocument();
    await userEvent.clear(password);
    await userEvent.type(password, "correct horse battery");
    await userEvent.click(screen.getByRole("button", { name: "Confirm" }));
    expect(await screen.findByText("Wrong code; check that the phone's clock is right")).toBeInTheDocument();
    await userEvent.clear(code);
    await userEvent.type(code, "654 321");
    await userEvent.click(screen.getByRole("button", { name: "Confirm" }));
    expect(await screen.findByText("On")).toBeInTheDocument();
    expect(calls.filter((c) => c.path === "/api/totp/enable").map((c) => c.body)).toEqual([
      { password: "wrong one!", code: "111111" },
      { password: "correct horse battery", code: "111111" },
      { password: "correct horse battery", code: "654321" },
    ]);
  });

  it("forgets the typed password when the setup is cancelled", async () => {
    localStorage.setItem(LANG_KEY, "en");
    fakeApi({
      "GET /api/totp": { body: { enabled: false } },
      "POST /api/totp/setup": { body: { secret, uri: `otpauth://totp/Mintyx:admin?secret=${secret}&issuer=Mintyx` } },
    });
    renderWithProviders(<TwoStepCard />);
    await userEvent.click(await screen.findByRole("button", { name: "Turn on two-step sign-in" }));
    await userEvent.type(await screen.findByLabelText("Current password"), "correct horse battery");
    await userEvent.click(screen.getByRole("button", { name: "Cancel" }));
    await userEvent.click(await screen.findByRole("button", { name: "Turn on two-step sign-in" }));
    expect(await screen.findByLabelText("Current password")).toHaveValue("");
  });

  it("takes the password and a code to turn it off", async () => {
    localStorage.setItem(LANG_KEY, "en");
    let enabled = true;
    fakeApi({
      "GET /api/totp": () => ({ body: { enabled } }),
      "POST /api/totp/disable": (call) => {
        const b = call.body as { password: string; code: string };
        if (b.password !== "correct horse battery") return invalid("password");
        enabled = false;
        return { status: 204 };
      },
    });
    renderWithProviders(<TwoStepCard />);
    const password = await screen.findByLabelText("Current password");
    await userEvent.type(password, "wrong one!");
    await userEvent.type(screen.getByLabelText("Code"), "123456");
    await userEvent.click(screen.getByRole("button", { name: "Turn off two-step sign-in" }));
    expect(await screen.findByText("The current password is wrong")).toBeInTheDocument();
    await userEvent.clear(password);
    await userEvent.type(password, "correct horse battery");
    await userEvent.click(screen.getByRole("button", { name: "Turn off two-step sign-in" }));
    await waitFor(() => expect(screen.getByText("Off")).toBeInTheDocument());
  });
});
