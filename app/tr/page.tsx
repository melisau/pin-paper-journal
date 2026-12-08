import LandingRoute from "@/components/landing/landing-route";
import { landingMetadata } from "@/lib/landing-metadata";

type SearchParams = Record<string, string | string[] | undefined>;

export const metadata = landingMetadata("tr");

export default function TurkishHomePage({ searchParams }: { searchParams: Promise<SearchParams> }) {
  return <LandingRoute lang="tr" searchParams={searchParams} />;
}
