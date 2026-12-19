import { cn } from "cn";
import type { ReactNode } from "react";

// A small uppercase mono label, the app's way of naming a section.
export const Label = ({
  children,
  className,
}: {
  children: ReactNode;
  className?: string;
}) => (
  <p
    className={cn(
      "text-gray-900 font-mono text-[11px] font-medium tracking-[0.08em] uppercase",
      className
    )}
  >
    {children}
  </p>
);

export const Heading = ({
  children,
  label,
  title,
}: {
  children: ReactNode;
  label: string;
  title: string;
}) => (
  <div className="max-w-[40rem]">
    <p className="text-rose-900 text-sm font-semibold">{label}</p>
    <h2 className="mt-3 text-[clamp(2rem,4vw,3rem)] leading-[1.08] font-semibold tracking-[-0.05em] text-balance">
      {title}
    </h2>
    <p className="text-gray-900 mt-4 text-lg leading-relaxed text-pretty">
      {children}
    </p>
  </div>
);

export const Section = ({
  children,
  className,
  id,
}: {
  children: ReactNode;
  className?: string;
  id?: string;
}) => (
  <section
    id={id}
    className={cn(
      "border-gray-400 scroll-mt-4 border-b px-6 py-16 sm:px-10 sm:py-24",
      className
    )}
  >
    {children}
  </section>
);
