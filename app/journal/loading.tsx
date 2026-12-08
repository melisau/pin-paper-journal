/** Shown while /journal loads: the same nav and shelf frame as the library, with skeleton covers. */
export default function JournalLoading() {
  return <main className="lib" aria-busy="true">
    <header className="lib-nav"><span className="lib-brand">Scraply</span></header>
    <section className="lib-shelf-section" role="status" aria-label="Defterler hazırlanıyor / Preparing journals">
      <div className="lib-track"><div className="lib-shelf"><ul className="lib-books">
        {[0, 1, 2, 3].map(i => <li key={i} className="lib-book lib-skeleton" aria-hidden="true"><span className="lib-cover"/><span className="lib-label"/><span className="lib-meta"/></li>)}
      </ul></div></div>
    </section>
  </main>;
}
