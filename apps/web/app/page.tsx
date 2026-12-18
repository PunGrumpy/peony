import Link from "next/link";
import type { CSSProperties } from "react";

import { BrewCommand } from "@/components/brew-command";
import { DownloadButton } from "@/components/buttons";
import { Demo } from "@/components/demo";
import { Mark } from "@/components/logo";
import { Panel } from "@/components/panel";
import { Heading, Label, Section } from "@/components/section";
import { clients, netbird, site, vpns } from "@/lib/site";
import { SitePage } from "@/components/site-page";
import { States } from "@/components/states";
import { Steps } from "@/components/steps";
import { VpnLogo } from "@/components/vpn-logo";

const riseDelay = (index: number): CSSProperties => ({
  animationDelay: `${index * 60}ms`,
});

const helper = [
  {
    body: "The helper takes one JSON request on stdin. Secrets never appear in arguments, where other processes could read them.",
    title: "One request, on stdin",
  },
  {
    body: "Line breaks, option-like values, WireGuard’s PostUp and PreDown hooks and OpenVPN’s scripts and plugins are rejected before they reach a config file or a command line.",
    title: "Every field is validated",
  },
  {
    body: "It only executes clients from Homebrew’s bin and sbin directories, never a path it was handed.",
    title: "Homebrew clients only",
  },
  {
    body: "Generated configs go to a root-only directory. FortiGate’s and OpenVPN’s are deleted as soon as the client has read them.",
    title: "Configs don’t linger",
  },
];

const Page = () => (
  <SitePage>
    <section className="grid items-center gap-5 px-4 pt-2 pb-10 sm:gap-10 sm:px-10 sm:pt-12 lg:grid-cols-[1fr_1.04fr] lg:gap-12 lg:pt-6 lg:pb-14">
      <div className="flex min-w-0 flex-col items-center py-4 text-center lg:items-start lg:text-left">
        <Link
          href="/changelog"
          className="rise text-gray-900 hover:text-gray-1000 inline-flex items-center gap-2 text-[13px]"
        >
          <span className="bg-rose-200 text-rose-900 rounded-full px-2.5 py-1 font-medium tabular-nums">
            v{site.version}
          </span>
          What’s new <span aria-hidden="true">→</span>
        </Link>
        <h1
          className="rise mt-6 text-[clamp(2.5rem,10vw,4.5rem)] leading-[1.02] font-semibold tracking-[-0.065em] lg:text-[clamp(2.6rem,6.1vw,4.75rem)]"
          style={riseDelay(1)}
        >
          Your VPNs,
          <br />
          <span className="text-rose-900 font-serif font-medium tracking-[-0.055em]">
            one click away.
          </span>
        </h1>
        <p
          className="rise text-gray-900 mt-5 max-w-[26rem] text-[clamp(1.0625rem,1.6vw,1.25rem)] leading-[1.5] tracking-[-0.018em] text-pretty"
          style={riseDelay(2)}
        >
          Switch networks from your Mac’s menu bar. Peony disconnects the old
          VPN first, then checks which hosts you can reach.
        </p>
        <div
          className="rise mt-6 flex flex-wrap items-center justify-center gap-x-5 gap-y-1 sm:mt-8"
          style={riseDelay(3)}
        >
          <DownloadButton />
          <a
            href="#install"
            className="text-gray-900 hover:text-gray-1000 py-2 text-[15px] font-medium"
          >
            Install guide <span aria-hidden="true">↓</span>
          </a>
        </div>
        <p className="text-gray-900 mt-4 text-[13px]">
          Free and open source · macOS 14 or later
        </p>
        <BrewCommand className="mt-5 sm:mt-7" />
      </div>
      <div className="desktop relative isolate mx-auto flex min-h-[600px] w-full max-w-[620px] min-w-0 flex-col overflow-hidden rounded-[32px]">
        <Demo />
      </div>
    </section>

    <section
      aria-label="Works with"
      className="border-gray-400 border-b px-6 pb-12 sm:px-10"
    >
      <p className="text-gray-900 mb-4 text-center text-[14px]">
        Works with the VPNs you already use
      </p>
      <ul className="text-gray-900 grid grid-cols-2 gap-x-4 gap-y-2 sm:grid-cols-3 xl:grid-cols-9 xl:gap-x-0">
        {vpns.map((vpn) => (
          <li
            key={vpn.id}
            className="flex h-12 items-center justify-center max-sm:last:col-span-2"
          >
            <VpnLogo id={vpn.id} className="h-8" style={{ width: vpn.width }} />
            <span className="sr-only">{vpn.name}</span>
          </li>
        ))}
      </ul>
    </section>

    <Section id="states">
      <Heading label="How it works" title="Know when you’re connected.">
        Choose a VPN with a click or a keyboard shortcut. See which hosts
        respond without opening a terminal.
      </Heading>
      <div className="mt-12">
        <States
          panels={{
            connecting: <Panel name="connecting" />,
            failed: <Panel name="failed" />,
            live: <Panel name="live" />,
            off: <Panel name="off" />,
            signIn: <Panel name="signIn" />,
            switching: <Panel name="switching" />,
          }}
        />
      </div>
    </Section>

    <Section id="security" className="pb-0 sm:pb-0">
      <Heading label="Security" title="Passwords belong in Keychain.">
        Peony stores passwords and VPN configurations in Keychain. For clients
        that need administrator access, a local helper sets up routes and DNS.
      </Heading>
      <ol className="border-gray-400 -mx-6 mt-12 grid border-t sm:-mx-10 sm:grid-cols-2 lg:grid-cols-4">
        {helper.map((item, index) => (
          <li
            key={item.title}
            className="border-gray-400 px-6 py-8 max-sm:not-last:border-b sm:px-10 sm:max-lg:odd:border-r sm:max-lg:nth-[-n+2]:border-b lg:px-8 lg:not-last:border-r lg:first:pl-10"
          >
            <Label className="tabular-nums">0{index + 1}</Label>
            <h3 className="mt-4 text-[16px] font-medium tracking-[-0.02em]">
              {item.title}
            </h3>
            <p className="text-gray-900 mt-1.5 text-[14px] leading-[1.5]">
              {item.body}
            </p>
          </li>
        ))}
      </ol>
      <p className="border-gray-400 text-gray-900 -mx-6 border-t px-6 py-5 text-[14px] sm:-mx-10 sm:px-10">
        Remove Peony and its helper with{" "}
        <code className="text-gray-1000 font-mono text-[13px] break-words">
          brew uninstall --zap peony
        </code>
        .
      </p>
    </Section>

    <Section id="install">
      <Heading label="Install" title="Set up your first VPN.">
        Install the clients you need from the list below. Peony isn’t notarized
        yet. On first launch, go to System Settings › Privacy &amp; Security and
        click Open Anyway.
      </Heading>
      <Steps />

      <table className="border-gray-400 mt-14 w-full border-t text-left text-[14px]">
        <caption className="sr-only">Clients for each kind of VPN</caption>
        <thead>
          <tr className="border-gray-400 border-b">
            <th scope="col" className="py-3 pr-6 font-normal">
              <Label>VPN</Label>
            </th>
            <th scope="col" className="py-3 font-normal">
              <Label>Client</Label>
            </th>
          </tr>
        </thead>
        <tbody className="divide-gray-400 divide-y">
          {clients.map((client) => (
            <tr key={client.command}>
              <th scope="row" className="py-3.5 pr-6 align-top font-medium">
                {client.vpn}
              </th>
              <td className="text-gray-900 py-3.5 font-mono text-[13px] [overflow-wrap:anywhere]">
                {client.command}
              </td>
            </tr>
          ))}
          <tr>
            <th scope="row" className="py-3.5 pr-6 align-top font-medium">
              NetBird
            </th>
            <td className="py-3.5">
              <a
                href={netbird}
                className="text-gray-900 hover:text-gray-1000 underline underline-offset-4"
              >
                NetBird’s installer
              </a>
            </td>
          </tr>
        </tbody>
      </table>
    </Section>

    <section className="border-gray-400 flex flex-col items-center border-b px-6 py-24 text-center sm:py-32">
      <Mark className="text-rose-700 size-12" />
      <h2 className="mt-6 font-serif text-[clamp(2.25rem,5vw,3.25rem)] leading-[1.08] font-medium tracking-[-0.035em]">
        One on.
        <br />
        <span className="text-gray-900">The rest stay off.</span>
      </h2>
      <div className="mt-9 flex max-w-full flex-col items-center gap-3">
        <DownloadButton />
        <BrewCommand />
      </div>
    </section>
  </SitePage>
);

export default Page;
