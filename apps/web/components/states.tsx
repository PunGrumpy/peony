"use client";

import { cn } from "cn";
import type { KeyboardEvent, ReactNode } from "react";
import { useState } from "react";

import { Mark } from "./logo";
import type { PanelName } from "./panel";

const states: {
  body: string;
  filled: 0 | 1 | 2;
  name: PanelName;
  title: string;
}[] = [
  {
    body: "Click a VPN or press ⌘1 to ⌘9 to connect.",
    filled: 0,
    name: "off",
    title: "Off",
  },
  {
    body: "Watch the flower fill in your menu bar. Press Escape to cancel.",
    filled: 1,
    name: "connecting",
    title: "Connecting",
  },
  {
    body: "Peony shows which VPN is leaving and which one comes next. It closes the old connection before starting the new one.",
    filled: 1,
    name: "switching",
    title: "Switching",
  },
  {
    body: "Peony lets NetBird use its existing session. If NetBird needs you to verify your account, choose Sign In to open your browser.",
    filled: 0,
    name: "signIn",
    title: "Sign-in required",
  },
  {
    body: "See your VPN in the menu bar. Open the panel for its address, connection time and a response time for each host that answered.",
    filled: 2,
    name: "live",
    title: "Connected",
  },
  {
    body: "When a tunnel won’t come up, Peony reads the client’s log and says why, in a sentence. The full log is in Settings.",
    filled: 0,
    name: "failed",
    title: "Failed",
  },
];

const tabId = (name: PanelName) => `state-tab-${name}`;

// The panels are rendered on the server and passed in, so this file ships no images.
export const States = ({
  panels,
}: {
  panels: Record<PanelName, ReactNode>;
}) => {
  const [active, setActive] = useState<PanelName>("live");

  // One is always open, so these are tabs: arrows move between them and the choice follows focus.
  const onKeyDown = (event: KeyboardEvent<HTMLDivElement>) => {
    const index = states.findIndex((state) => state.name === active);
    const target = {
      ArrowDown: states[(index + 1) % states.length],
      ArrowUp: states[(index - 1 + states.length) % states.length],
      End: states.at(-1),
      Home: states[0],
    }[event.key];
    if (!target) {
      return;
    }
    event.preventDefault();
    setActive(target.name);
    document.getElementById(tabId(target.name))?.focus();
  };

  return (
    <div className="grid items-center lg:grid-cols-[minmax(0,5fr)_minmax(0,7fr)]">
      <div
        role="tablist"
        aria-label="Panel states"
        aria-orientation="vertical"
        onKeyDown={onKeyDown}
        className="divide-gray-400 border-gray-400 flex flex-col divide-y border-y"
      >
        {states.map((state) => {
          const open = state.name === active;
          return (
            <button
              key={state.name}
              type="button"
              role="tab"
              id={tabId(state.name)}
              aria-selected={open}
              aria-controls="state-panel"
              aria-labelledby={`${tabId(state.name)}-title`}
              aria-describedby={`${tabId(state.name)}-body`}
              tabIndex={open ? 0 : -1}
              onClick={() => setActive(state.name)}
              className={cn(
                "text-left",
                open ? "text-gray-1000" : "text-gray-900 hover:text-gray-1000"
              )}
            >
              <span
                id={`${tabId(state.name)}-title`}
                className="flex h-12 items-center gap-3 text-[16px] font-medium tracking-[-0.02em]"
              >
                <Mark
                  filled={state.filled}
                  className={cn("size-[18px]", open && "text-rose-900")}
                />
                {state.title}
              </span>
              <span
                className={cn(
                  "grid",
                  open ? "grid-rows-[1fr]" : "grid-rows-[0fr] opacity-0"
                )}
              >
                <span
                  id={`${tabId(state.name)}-body`}
                  className="text-gray-900 min-h-0 overflow-hidden text-[14px] leading-[1.5]"
                >
                  <span className="block max-w-[26rem] pb-4 pl-[30px]">
                    {state.body}
                  </span>
                </span>
              </span>
            </button>
          );
        })}
      </div>

      <div
        role="tabpanel"
        id="state-panel"
        aria-labelledby={tabId(active)}
        className="from-rose-100 to-rose-300 mt-10 grid grid-cols-[minmax(0,1fr)] justify-items-center overflow-hidden rounded-[28px] bg-linear-to-br px-4 py-8 lg:mt-0 lg:ml-12"
      >
        {states.map((state) => (
          <div
            key={state.name}
            aria-hidden={state.name !== active}
            className={cn(
              "col-start-1 row-start-1 w-full max-w-[320px]",
              state.name !== active && "invisible"
            )}
          >
            {panels[state.name]}
          </div>
        ))}
      </div>
    </div>
  );
};
