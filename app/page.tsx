import LandingRoute from "@/components/landing/landing-route";
import { landingMetadata } from "@/lib/landing-metadata";

type SearchParams = Record<string, string | string[] | undefined>;

export const metadata = landingMetadata("en");

export default function HomePage({ searchParams }: { searchParams: Promise<SearchParams> }) {
  return <LandingRoute lang="en" searchParams={searchParams} />;
}
