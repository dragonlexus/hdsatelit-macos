/* Modificat de moneasoftware.com si hdsatelit.com, 2026 */
#ifndef __LIBSIG_COMP_H
#define __LIBSIG_COMP_H

#if defined(__clang__) && !__has_feature(cxx_exceptions)
/* MAC1312A: enigma2 se compileaza fara exceptii; clang (macOS) refuza `try` din antetele sigc++ 3.x chiar si in sabloane
 * nefolosite, gcc nu. Numai pentru antetele sigc++: try/catch devin blocuri obisnuite (catch nu se executa niciodata). */
#define try if (true)
#define catch(...) if (false)
#include <sigc++/sigc++.h>
#undef try
#undef catch
#else
#include <sigc++/sigc++.h>
#endif

/* Leaga un semnal de o metoda a obiectului curent:
 *   void bla::foo(int x);
 *   sigc::signal<void(int)> testSig;
 *   CONNECT(testSig, bla::foo);
 * Semnalul si metoda trebuie sa aiba aceeasi semnatura.
 */
#define CONNECT(SENDER, EMPFAENGER) SENDER.connect(sigc::mem_fun(*this, &EMPFAENGER))

#endif // __LIBSIG_COMP_H
