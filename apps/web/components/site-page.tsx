import type { ReactNode } from "react";

import { SiteFooter } from "./site-footer";
import { SiteHeader } from "./site-header";

export const SitePage = ({ children }: { children: ReactNode }) => (
  <>
    <a href="#main" className="sr-only focus:not-sr-only focus:p-4">
      Skip to content
    </a>
    <SiteHeader />
    <div className="mx-auto flex w-full max-w-[1200px] flex-1 flex-col">
      <main id="main" className="flex flex-1 flex-col">
        {children}
      </main>
      <SiteFooter />
    </div>
  </>
);

// A narrow column for pages that are mostly reading. It takes the height a short page leaves over.
export const Article = ({ children }: { children: ReactNode }) => (
  <article className="border-gray-400 flex-1 border-b px-6 py-16 sm:px-10 sm:py-24">
    <div className="max-w-[680px]">{children}</div>
  </article>
);

export const Title = ({ children }: { children: ReactNode }) => (
  <h1 className="mt-3 font-serif text-[clamp(2.25rem,5vw,3.25rem)] leading-[1.08] font-medium tracking-[-0.035em]">
    {children}
  </h1>
);
