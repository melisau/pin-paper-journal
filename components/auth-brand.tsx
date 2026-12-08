import { BrandMark } from "@/components/brand-mark";

/** Logo and wordmark at the top of every sign-in, recovery and account card, matching the site header. */
export function AuthBrand() {
  return <div className="auth-mark"><BrandMark/><span>Scraply</span></div>;
}
