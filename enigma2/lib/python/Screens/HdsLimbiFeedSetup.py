# -*- coding: utf-8 -*-
# Copyright (C) 2026 moneasoftware.com si hdsatelit.com
# SPDX-License-Identifier: GPL-2.0-only
from Screens.Screen import Screen
from Components.ConfigList import ConfigListScreen
from Components.ActionMap import ActionMap
from Components.Sources.StaticText import StaticText
from Components.config import getConfigListEntry, configfile
from Components.HdsLimbiFeed import initConfig


def contextStergereLimba():
    from Components.config import config
    from Components.Language import language
    from Components.HdsLimbiFeed import aleasa
    return (language.getActiveLanguage(), aleasa(), config.osd.language.value)


def motivStergereLimba():
    """Garda ecranului, comuna cu pagina limbii; politica ramane in gestionar."""
    from Components import HdsExtensiiLucru as L, HdsLimbaRestaurare as R
    from Components.Language import language, cataloageDisponibile
    motiv = L.motivOcupat()
    if motiv:
        return motiv[0]
    if any(getattr(ceas, 'lucrare', None) is not None for ceas in R._CEAS):
        return _("Așteaptă să se termine descărcarea limbii și a completărilor.")
    activa = language.getActiveLanguage()
    date = language.toate.get(activa)
    cataloage = cataloageDisponibile()
    if not date or not cataloage or date[1] not in cataloage:
        return _("Catalogul limbii curente lipsește. Instalează-l înainte de a șterge alte limbi.")
    return None


def planStergereLimba(catalog, p):
    from Components import HdsExtensiiLucru as L, HdsPachete as P
    if p is None or not p.instalat or not P.esteLimba(p.nume):
        return None, (_("Limba nu mai este instalată. Reîncarcă lista."), 'rau')
    motiv = motivStergereLimba()
    if motiv:
        return None, (motiv, 'rau')
    plan, eroare = L.planStergere(catalog, p)
    if plan is not None:
        plan['implicitRenunta'] = True
        plan['buton'] = _("Da")
        if p.nume.startswith('enigma2-hdsatelit-po-') and '--autoremove' not in plan['argumente']:
            plan['nota'] += ' ' + _("Se șterge numai catalogul acestei limbi. Ajutorul și modelele OCR rămân instalate.")
        plan['context_limba'] = contextStergereLimba()
        plan['semn_catalog_limba'] = L.semnCatalog(catalog)
    return plan, eroare


def revalideazaStergereaLimbii(catalog, plan):
    from Components import HdsExtensiiLucru as L
    if (contextStergereLimba() != plan.get('context_limba') or
            L.semnCatalog(catalog) != plan.get('semn_catalog_limba')):
        return _("Alegerea limbii sau lista instalată s-a schimbat. Verifică lista și confirmă din nou.")
    pachete = plan.get('pachete') or []
    p = catalog.pachete.get(pachete[0]) if len(pachete) == 1 else None
    nou, eroare = planStergereLimba(catalog, p)
    if nou is None:
        return eroare[0]
    if any(nou.get(k) != plan.get(k) for k in ('argumente', 'pachete', 'tinte')):
        return _("Alegerea limbii sau lista instalată s-a schimbat. Verifică lista și confirmă din nou.")
    return None


def deschideLimbi(session, inapoi=None):
    """Aceeasi fila, aceleasi planuri si aceeasi tranzactie ca in Extensii."""
    from Screens.HdsExtensii import HdsExtensii, HdsExtensiiActiune, RANDURI_VALORI
    from Components import HdsExtensiiLucru as L, HdsPachete as P
    randuri = ''.join('<widget name="valori%d" position="20,190" size="860,40" '
        'font="Regular;20" noWrap="1" transparent="1" zPosition="2" />' % i for i in range(RANDURI_VALORI))

    class StergereLimba(HdsExtensiiActiune):
        skin = (HdsExtensiiActiune.skin.replace('size="900,560"', 'size="900,700"')
            .replace('size="860,56" font="Regular;20"', 'size="860,160" font="Regular;20"')
            .replace('position="250,190" size="630,140"', 'position="20,190" size="860,140"')
            .replace('position="20,496" size="860,56"', 'position="20,580" size="860,100"')
            .replace('</screen>', randuri + '</screen>'))

        def __init__(self, session, plan, catalog):
            self.catalogLimbi = catalog
            HdsExtensiiActiune.__init__(self, session, plan)

        def _pregateste(self):
            from Screens.HdsExtensii import _puneValori
            HdsExtensiiActiune._pregateste(self)
            self['etichete'].hide()
            _puneValori(self, 'valori', [a + ': ' + b if a else b
                for a, b in self.plan.get('randuri', ())], 60)

        def _butoane(self, butoane, index=0):
            if self.faza == 'confirmare':
                butoane = [_("Da"), _("Nu")]
            HdsExtensiiActiune._butoane(self, butoane, index)

        def _porneste(self):
            motiv = revalideazaStergereaLimbii(self.catalogLimbi, self.plan)
            if motiv:
                self['nota'].setText(motiv)
                return
            HdsExtensiiActiune._porneste(self)

    class LimbiInstalate(HdsExtensii):
        def _deschide(self, plan):
            if plan.get('fel') != 'sterge':
                return HdsExtensii._deschide(self, plan)
            nume = plan.get('pachete') or []
            p = self.catalog.pachete.get(nume[0]) if len(nume) == 1 else None
            if p is None or not P.esteLimba(p.nume):
                return HdsExtensii._deschide(self, plan)
            plan, eroare = planStergereLimba(self.catalog, p)
            if plan is None:
                self._mesaj(*eroare)
                return
            plan.setdefault('titluri', L.titluri(self.catalog))
            self.session.openWithCallback(self._dupaActiune, StergereLimba, plan, self.catalog)

    if inapoi is None:
        return session.open(LimbiInstalate, fila='limbi')
    return session.openWithCallback(inapoi, LimbiInstalate, fila='limbi')


class HdsLimbiFeedSetup(Screen, ConfigListScreen):
    skin = """
    <screen name="HdsLimbiFeedSetup" resolution="1920,1080" position="center,center" size="1100,560" title="Descărcarea limbilor">
        <widget name="config" position="30,25" size="1040,130" font="Regular;25" itemHeight="55" />
        <widget source="descriere" render="Label" position="30,180" size="1040,230" font="Regular;25" />
        <widget source="taste" render="Label" position="30,455" size="1040,70" font="Regular;25" />
    </screen>"""

    def __init__(self, session):
        Screen.__init__(self, session)
        self.setTitle(_("Descărcarea limbilor"))
        self.campuri = initConfig()
        ConfigListScreen.__init__(self, [getConfigListEntry(_(text), e) for text, e in zip(
            ("Descarcă automat limba aleasă", "Descarcă ajutorul și modelul OCR al limbii"), self.campuri)], session=session)
        self["descriere"] = StaticText(_("Fără internet, alegerea se păstrează până la prima conexiune. "
            "Se descarcă numai limba aleasă și completările ei disponibile. "
            "Albastru deschide direct lista limbilor. Limba activă și limba salvată sunt protejate."))
        self["taste"] = StaticText(_("Roșu: Anulează   Verde: Salvează   Albastru: Limbi instalate"))
        self["actiuni"] = ActionMap(["OkCancelActions", "ColorActions"],
            {"cancel": self.anuleaza, "red": self.anuleaza, "green": self.salveaza,
             "ok": self.salveaza, "blue": self.extensii}, -2)

    def anuleaza(self):
        for e in self.campuri:
            e.cancel()
        self.close()

    def salveaza(self):
        for e in self.campuri:
            e.save()
        configfile.save()
        from Components import HdsLimbaRestaurare
        HdsLimbaRestaurare.cereAcum(self.session)
        self.close()

    def extensii(self):
        deschideLimbi(self.session)
