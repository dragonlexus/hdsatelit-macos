/* HD Satelit pentru macOS (MAC1312A, 13.12.2026): main() al programului.
 * Cocoa (si deci SDL pe macOS) cere ca fereastra, desenul si evenimentele sa fie pe firul principal al procesului. In
 * enigma2 firul principal ruleaza Python si bucla eMain, iar SDL are firul lui (gSDLDC::thread). Pe Mac inversam:
 * enigma2 (functia hds_e2_main, adica main() din main/enigma.cpp) porneste pe un fir nou, cu stiva mare, iar firul
 * principal executa ce i se preda prin hdsMacPeFirulPrincipal(): SDL_Init si bucla gSDLDC::thread. Scris de noi. */
#include <pthread.h>
#include <signal.h>
#include <stdlib.h>
#include <stdio.h>
#include <deque>
#include <mutex>
#include <condition_variable>
#include <unistd.h>
#include <mach-o/dyld.h>

extern int hds_e2_main(int argc, char **argv);

namespace {
struct Lucru { void (*f)(void *); void *arg; bool *gata; };
std::mutex lacat;
std::condition_variable cv;
std::deque<Lucru> coada;
pthread_t principal;
struct Argumente { int argc; char **argv; };

void *fir_enigma2(void *p)
{
	Argumente *a = (Argumente *)p;
	int r = hds_e2_main(a->argc, a->argv);
	fflush(stdout);
	fflush(stderr);
	if (r == 2 || r == 3 || r == 4) {
		/* repornirea interfetei (limba, pluginuri, actualizare): pe receptor si pe Linux o face scriptul care o porneste;
		 * pe Mac acelasi proces se reia pe sine (aceeasi iconita in Dock, aceleasi variabile de mediu) */
		char cale[4096];
		uint32_t n = sizeof(cale);
		if (_NSGetExecutablePath(cale, &n) == 0)
			execv(cale, a->argv);
	}
	/* enigma2 a iesit (setarile sunt deja scrise de Python): procesul se termina fara destructorii globali. Destructorul lui
	 * gSDLDC ar inchide fereastra de pe acest fir, iar AppKit opreste atunci programul cu SIGTRAP („enigma2 quit unexpectedly”) */
	_exit(r);
	return nullptr;
}
}

extern "C" int hdsMacEFirulPrincipal(void)
{
	return pthread_equal(pthread_self(), principal);
}

extern "C" void hdsMacPeFirulPrincipal(void (*f)(void *), void *arg, int asteapta)
{
	if (hdsMacEFirulPrincipal()) {
		f(arg);
		return;
	}
	bool gata = false;
	{
		std::lock_guard<std::mutex> l(lacat);
		coada.push_back(Lucru{f, arg, asteapta ? &gata : nullptr});
	}
	cv.notify_all();
	if (asteapta) {
		std::unique_lock<std::mutex> l(lacat);
		cv.wait(l, [&] { return gata; });
	}
}

int main(int argc, char **argv)
{
	principal = pthread_self();
	setvbuf(stdout, nullptr, _IOLBF, 0); /* jurnalul consolei pe rand, si cand iesirea e un fisier (lansatorul .app) */
	setvbuf(stderr, nullptr, _IONBF, 0);
	signal(SIGPIPE, SIG_IGN); /* pe Linux trimiterile folosesc MSG_NOSIGNAL; pe Darwin il ignoram pentru tot procesul */
	static Argumente a = {argc, argv};
	pthread_attr_t at;
	pthread_attr_init(&at);
	pthread_attr_setstacksize(&at, 16 * 1024 * 1024); /* ca firul principal Linux: Python si skin-urile au recursii adanci */
	pthread_t t;
	if (pthread_create(&t, &at, fir_enigma2, &a)) {
		fprintf(stderr, "HD Satelit: nu pot porni firul enigma2\n");
		return 1;
	}
	pthread_attr_destroy(&at);
	for (;;) {
		Lucru l;
		{
			std::unique_lock<std::mutex> u(lacat);
			cv.wait(u, [] { return !coada.empty(); });
			l = coada.front();
			coada.pop_front();
		}
		l.f(l.arg); /* bucla SDL (gSDLDC::thread) nu se mai intoarce: ramane aici pana iese enigma2 */
		if (l.gata) {
			std::lock_guard<std::mutex> u(lacat);
			*l.gata = true;
			cv.notify_all();
		}
	}
}
