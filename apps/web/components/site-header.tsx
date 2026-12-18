import Link from "next/link";

import { GitHubButton } from "./buttons";
import { Logo } from "./logo";

const links = [
  { href: "/#states", label: "How it works" },
  { href: "/#security", label: "Security" },
  { href: "/#install", label: "Install" },
  { href: "/changelog", label: "Changelog" },
];

export const SiteHeader = () => (
  <header>
    <div className="mx-auto flex h-[76px] max-w-[1200px] items-center justify-between gap-6 px-6 sm:px-10">
      <Link
        href="/"
        aria-label="Peony home"
        className="press justify-self-start"
      >
        <Logo />
      </Link>
      <nav
        aria-label="Main"
        className="ml-auto hidden items-center gap-2 md:flex"
      >
        {links.map((link) => (
          <Link
            key={link.href}
            href={link.href}
            className="text-gray-900 hover:text-gray-1000 px-3 py-1.5 text-[14px]"
          >
            {link.label}
          </Link>
        ))}
      </nav>
      <GitHubButton size="small" />
    </div>
  </header>
);
