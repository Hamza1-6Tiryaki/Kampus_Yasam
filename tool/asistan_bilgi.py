"""AtaAsistan'ın bilgi dosyasını üretir: assets/data/asistan_bilgi.json

    python tool/asistan_bilgi.py <calendar.json, units.json klasörü>

Kurallar üniversitenin yürürlükteki metinlerinden madde madde yazılmıştır (28.12.2026'da
karşılaştırıldı; Sınav Yönetmeliği'nin son değişikliği 26.09.2026). Metinde olmayan kural
eklenmez. Etiketler tool/asistan_egit.py ile aynıdır.
"""
import json
import pathlib
import sys

SOURCE = pathlib.Path(sys.argv[1])
OUT = pathlib.Path(__file__).parent.parent / "assets/data/asistan_bilgi.json"
SITE = "https://atauni.edu.tr/ogrenci-isleri-daire-baskanligi"
FILES = SITE + "/wp-content/uploads/sites/18/2026"
LAW = "https://www.mevzuat.gov.tr/mevzuat?MevzuatNo={}&MevzuatTur=8&MevzuatTertip=5"
SINAV = "Ön Lisans ve Lisans Eğitim-Öğretim ve Sınav Yönetmeliği"
CAP = "Çift Anadal ve Yandal Programı Uygulama Esasları"
YAZ = "Yaz Okulu Yönetmeliği"
YATAY = "Kurum İçi ve Kurumlar Arası Yatay Geçişler ve Kredi Transferi Uygulama Esasları"
STAJ = "Uygulamalı Eğitimler Yönergesi"
URLS = {
    SINAV: LAW.format(23757),
    YAZ: LAW.format(31537),
    CAP: FILES + "/04/Ataturk-Universitesi-Cift-Anadal-Programi-ve-Yandal-Program-Uygulama-Esaslari_28042026.pdf",
    YATAY: FILES + "/04/Ataturk-Universitesi-Onlisans-ve-Lisans-Duzeyinde-Kurum-Ici-ve-Kurumlar-Arasi"
                   "-Yatay-Gecisler-ve-Kredi-Transferi-Yapilmasii-ile-Ilgili-Uygulama-Esaslari_28042026.pdf",
    STAJ: FILES + "/04/Ataturk-Universitesi-Uygulamali-Egitimler-Yonergesi_28042026.pdf",
}


def topic(id, title, text="", doc=None, article=None, unit=None, calendar=None, check=False, detail=None):
    """text: kısa cevap. detail: "Ayrıntılar"a dokununca açılan kısım."""
    t = {"id": id, "title": title, "text": text}
    if doc:
        t["source"] = {"doc": doc, "article": article, "url": URLS.get(doc, SITE + "/mevzuat")}
    if unit:
        t["unit"] = unit
    if calendar:
        t["calendar"] = calendar
    if detail:
        t["detail"] = detail
    if check:
        t["check"] = True
    return t


# unit "fakulte": öğrencinin kendi fakültesi
TOPICS = [
    topic("mazeret", "Mazeret sınavı",
          "Mazeretin bittiği günden sonra en geç 3 iş günü içinde belgenle fakültene başvur.\n\n"
          "Ara sınavda mazeret sınavı hakkın var, quizde yok. Finale giremediysen bütünlemeye girersin.",
          SINAV, "Madde 20/6-e, 32 ve 33; Yaz Okulu Yönetmeliği Madde 9", "fakulte",
          detail="Geç bildirilen mazeret kabul edilmez; son kararı yönetim kurulu verir.\n\n"
          "Bütünlemeye de mazeretle giremezsen mazeret sınavı istenebilir. Bütünleme yapılmayan birimlerde final "
          "için, yaz okulunda hem ara sınav hem final için hak var.\n\n"
          "Mazeret sınavına da girmezsen ikinci hak verilmez."),
    topic("agno_dusuk", "AGNO 2.00'ın altında",
          "AGNO'n iki dönem üst üste 2.00'ın altında kalırsa sonraki dönemlerden yeni ders alamazsın; önce "
          "FF'lerini almak zorundasın.",
          SINAV, "Madde 29", "fakulte", check=True,
          detail="İstersen AA dışındaki derslerini de tekrarlayabilirsin. AGNO'n 2.00'a çıkınca normal devam edersin.\n\n"
          "Yıllık ya da sınıf geçme sistemindeki birimlerde kural farklıdır."),
    topic("dc_dd", "DC ve DD notu",
          "Mezun olurken AGNO'n 2.00 ve üzerindeyse DC ve DD aldığın dersler başarılı sayılır.\n\n"
          "Bütünlemeye girebilirsin, ama bütünleme notu finalin yerine geçer: harf notun düşebilir.",
          SINAV, "Madde 20/6-ç ve 27", "fakulte"),
    topic("mezuniyet", "Mezuniyet şartı",
          "Lisansta (4 yıllık) 240, ön lisansta 120 AKTS'yi başarıyla tamamlaman ve AGNO'nun en az 2.00 olması "
          "gerekir. Zorunlu stajın varsa o da bitmeli.",
          SINAV, "Madde 20/6-g, 40 ve 41", "oidb", check=True,
          detail="Normal süre sonunda tek eksiğin AGNO ise, 2.00'a çıkarmak için istediğin derslerden mezuniyet AGNO "
          "baraj sınavına girebilirsin."),
    topic("kayit_kacirdim", "Ders kaydını kaçırdım",
          "Kayıt yaptırmazsan o dönem derse ve sınava giremezsin. Haklı bir mazeretin varsa belgenle hemen "
          "fakültene başvur: yönetim kurulu kabul ederse mazeretli kayıt haftasında kaydolursun.",
          SINAV, "Madde 12/2", "fakulte", ["Ders Kayıtları", "Mazeretli Ders Kaydı"],
          detail="Kaydolana kadar geçen süre devamsızlıktan sayılır. Kayıtsız geçen dönem azami öğrenim sürenden yine "
          "de gider."),
    topic("devamsizlik", "Devamsızlık hakkı",
          "Derslerin en çok %20'sini kaçırabilirsin; en az %80'ine gelmek zorunlu. Raporlu günler de "
          "devamsızlıktan sayılır.",
          SINAV, "Madde 12/4, 19, 27 ve 33", "fakulte",
          detail="Sınırı aşarsan notun Z olur ve AGNO'da FF gibi hesaplanır.\n\nDaha önce devamını aldığın dersi tekrar "
          "alıyorsan gelmek zorunda değilsin; uygulamalı ve laboratuvarlı dersler ile yaz okulu hariç.\n\n"
          "Kalan hakkını dersin hocasından öğren."),
    topic("tek_ders", "Tek ders sınavı",
          "Mezuniyetine yalnızca FF aldığın tek ders kaldıysa ve o dersin devam şartını yerine getirdiysen "
          "girebilirsin. Dilekçeyle fakültene başvurman gerekir.",
          SINAV, "Madde 20/6-d", "fakulte", ["Tek Ders"],
          detail="Uygulama şartı da tamam olmalı, azami öğrenim süren dolmamış olmalı. Tarihi takip etmek sana ait.\n\n"
          "Yıllık sistemdeki birimlerde, kendi esaslarında varsa, üç ders sınavı yapılır."),
    topic("itiraz", "Sınav notuna itiraz",
          "Not ilan edildikten sonra 3 iş günü içinde bölümüne ya da dekanlığa dilekçe ver. İtiraz yalnızca "
          "maddi hata içindir (yanlış toplama, okunmayan soru gibi).",
          SINAV, "Madde 24", "fakulte",
          detail="Hata varsa yönetim kurulu kararıyla düzeltilir ve ilan edilir."),
    topic("ekle_sil", "Ders ekleme ve bırakma",
          "Kayıt bitişinden sonraki ilk iki hafta içinde, danışmanınla birlikte ders bırakıp yerine yenisini "
          "alabilirsin.",
          SINAV, "Madde 15/7 ve 15/8", "fakulte", ["Ders Değiştirme"],
          detail="Yeni dersin kaçırdığın haftaları devamsızlıktan sayılır. Bu sürede bırakmadığın seçmeli ders zorunlu "
          "ders gibi işlem görür."),
    topic("kayit_dondurma", "Kayıt dondurma",
          "Dönemin ilk 10 iş günü içinde, haklı mazeretini gösteren belgeyle fakültene başvur. Sağlık nedeninde "
          "bu süre aranmaz.",
          SINAV, "Madde 32 ve 34", "fakulte",
          detail="Kararı yönetim kurulu verir. En az bir dönem, sağlık dışındaki nedenlerle toplam en çok dört dönem "
          "dondurulur.\n\nDondurduğun dönemde derse ve sınava giremezsin; azami öğrenim süren o kadar uzar."),
    topic("cap", "Çift anadal (ÇAP)",
          "Başvuru için:\n• AGNO en az 2.80\n• Alttan dersin olmaması\n• Sınıfında ilk %20'de olmak (ya da "
          "giriş puanının o programın taban puanına yetmesi)",
          CAP, "Madde 9", "oidb", check=True,
          detail="O yarıyıla kadarki bütün dersleri geçmiş olmalısın. İlk %20'de değilsen "
          "giriş puanın, istediğin programın ilgili yıldaki taban puanından az olmamalı.\n\nDört yıllık bölümde başvuru 3. yarıyılın başından 5. "
          "yarıyılın başına kadardır. 2026-2027 için son başvuru 11 Eylül 2026'ydı."),
    topic("yandal", "Yandal",
          "Başvuru için AGNO en az 2.50 olmalı ve bütün kredili dersleri geçmiş olmalısın. Devam ederken anadal "
          "AGNO'n 2.40'ın altına düşerse yandal kaydın silinir.",
          CAP, "Madde 14", "oidb", check=True,
          detail="Başvuru 3. yarıyılın başından 6. yarıyılın başına kadardır. 2026-2027 için son başvuru 11 Eylül "
          "2026'ydı."),
    topic("yatay_gecis", "Yatay geçiş",
          "Alttan dersin olmamalı ve AGNO'n yetmeli:\n"
          "• Başka üniversiteden Atatürk'e: 2.40\n"
          "• Üniversite içinde lisans: 3-4. yarıyıla 2.60, 5-6. yarıyıla 2.70\n"
          "• Üniversite içinde ön lisans: 2. yarıyıla 2.50, 3. yarıyıla 2.60",
          YATAY, "Madde 6, 7, 9 ve 12", "oidb", ["Yatay Geçiş"], check=True,
          detail="Başka üniversiteden gelirken bu şartı tutturamasan da giriş puanın o programın taban puanına yetiyorsa "
          "başvurabilirsin. Kurum içinde ise giriş puanın ayrıca, eşdeğer programların Türkiye'deki en düşük "
          "taban puanından az olmamalı.\n\n"
          "Lisansın ilk ve son yılına, ön lisansın ilk ve son yarıyılına geçilemez. Beş yıllık bölümlerde 7-8. "
          "yarıyıl için sınır 2.80.\n\n"
          "Kontenjan sınırlı; sıralama AGNO ve giriş puanıyla yapılır. Kurum içi kontenjan ve tarihleri "
          "fakülteler ilan eder."),
    topic("yaz_okulu", "Yaz okulunda kaç ders?",
          "En fazla 20 AKTS alabilirsin. Derslere devam zorunlu, bütünleme yapılmaz.",
          YAZ, "Madde 8 ve 9", "fakulte", ["Yaz Okulu"],
          detail="Tek bir ders 20 AKTS'yi aşıyorsa yalnızca o dersi alırsın. Yaz okulu sonunda mezuniyetine bir ders "
          "kalacaksa ek bir ders daha verilebilir."),
    topic("staj", "Staj",
          "En az 20 iş günüdür. Dönem içinde ve yaz okulu sırasında da yapılabilir: haftada en az 3 gün olmalı, "
          "ders ya da sınav gününe gelmemeli.\n\nYerini en az 30 gün önce bölümüne bildir, ÖBS işlemini en geç "
          "20 gün önce başlat.",
          STAJ, "Madde 21 ve 23", "fakulte",
          detail="Staj esas olarak ara tatilde ya da yazın yapılır. Kendi bulduğun yer için staj komisyonunun onayı "
          "gerekir."),
    topic("takvim_final", "Final tarihleri", calendar=["Yarıyıl Sonu"]),
    topic("takvim_but", "Bütünleme tarihleri", calendar=["Bütünleme"]),
    topic("takvim_kayit", "Ders kaydı tarihleri", calendar=["Ders Kayıtları"]),
    topic("takvim_ders", "Derslerin başlangıcı ve bitişi",
          "Resmî tatiller ve vize haftaları elimdeki takvimde yok.", calendar=["Eğitim-Öğretim"]),
    topic("takvim_yaz", "Yaz okulu tarihi", calendar=["Yaz Okulu"]),
    topic("belge", "Belge, harç ve diploma",
          "Öğrenci belgesi, transkript, harç, mezuniyet ve diploma işlemleri Öğrenci İşleri Daire "
          "Başkanlığı'nda yapılır.", unit="oidb"),
    topic("kutuphane", "Kütüphane",
          "Kitap ödünç alma, veritabanları ve çalışma salonları Merkez Kütüphane'de. Mezun olurken ilişik kesme "
          "de burada yapılır.", unit="kutuphane"),
    topic("sks", "Yemekhane, kulüp, burs ve spor",
          "Yemekhane, öğrenci kulüpleri, kısmi zamanlı çalışma, burs ve spor tesisleriyle Sağlık, Kültür ve "
          "Spor Daire Başkanlığı (SKS) ilgilenir.", unit="sks"),
    topic("kariyer", "Kariyer Merkezi",
          "Kariyer danışmanlığı, staj ve iş ilanları ile mezun izleme için Kariyer Merkezi'ne (KARMER) "
          "başvurabilirsin.", unit="kariyer"),
    topic("fakulte", "Fakülte iletişimi", "Fakültenin iletişim bilgileri:", unit="fakulte"),
]
# Soruda hesaplanacak sayı ya da gün yoksa gösterilen yorum. Kural değil, tavsiyedir.
TIPS = {
    "mazeret": "Burada en çok süre yakıyor. Belgeni eline alır almaz başvur, \"sonra veririm\" deme.",
    "agno_dusuk": "Yeni ders alamamak kötü görünse de FF'leri temizlemek ortalamayı en hızlı yükselten yol. "
                  "Ortalamanı yazarsan ne kadar eksiğin olduğunu söylerim.",
    "dc_dd": "Ortalaman rahatça 2.00'ın üstündeyse riske girmeye değmeyebilir. Sınırdaysan ve çalıştıysan bütünleme mantıklı.",
    "mezuniyet": "Son döneme bırakmadan transkriptinden AKTS'ni ve stajını kontrol et; sürprizler genelde orada çıkar.",
    "kayit_kacirdim": "Ne kadar erken gidersen o kadar iyi: her geçen hafta devamsızlığına yazılıyor.",
    "tek_ders": "Bu sınavda yıl içi notların hesaba katılmaz. Yani temiz bir sayfa; yalnızca o sınava odaklan.",
    "itiraz": "\"Daha yüksek bekliyordum\" yetmez; toplama ya da okuma hatası olduğunu düşünüyorsan başvurmaya değer.",
    "ekle_sil": "Değiştireceksen ilk hafta yap; ikinci haftaya kalırsan yeni derse devamsızlıkla başlarsın.",
    "cap": "ÇAP iki bölümün yükünü birden getirir. Emin değilsen yandal daha hafif bir başlangıç.",
    "yandal": "Mezuniyetini geciktirmez; bitiremesen de anadalın etkilenmez. Denemek için riski düşük.",
    "yatay_gecis": "Şartı tutturmak kabul demek değil, sıralamaya giriyorsun. Ortalamanı yazarsan hangi yolun açık "
                   "olduğunu söylerim.",
    "yaz_okulu": "Yedi haftaya sığdığı için tempo yüksek. Seni en çok geride tutan dersi seç, sınırı doldurmaya çalışma.",
    "staj": "Yer bulmak evraktan uzun sürer; aramaya başvuru tarihinden epey önce başla.",
    "takvim_final": "AKTS'si yüksek ve sınırda olduğun derslerden başla; ortalamana en çok onlar etki eder.",
    "takvim_but": "Bütünleme notu finalin yerine geçer. Gerçekten yükseltebileceğin derslere gir.",
    "takvim_kayit": "Son güne bırakma: kaydın danışman onayıyla tamamlanıyor.",
}
# calendar.json'da olmayan tarihler: 2026-2027 Akademik Takvimi (17.04.2026 Senato kararı)
EXTRA = [
    ("Ders Değiştirme (Ekle-Bırak) Haftası", "Güz Yarıyılı", "2026-09-28", "2026-10-11"),
    ("Mazeretli Ders Kaydı Onayı", "Güz Yarıyılı", "2026-10-05", "2026-10-11"),
    ("Tek Ders ve Azami Süre Sonu Sınavları", "Güz Yarıyılı", "2027-01-25", "2027-02-07"),
    ("Kurumlar Arası Yatay Geçiş Başvurusu", "Güz Yarıyılı", "2026-08-01", "2026-08-15"),
    ("Kurumlar Arası Yatay Geçiş Başvurusu", "Bahar Yarıyılı", "2027-01-18", "2027-01-27"),
    ("Ders Değiştirme (Ekle-Bırak) Haftası", "Bahar Yarıyılı", "2027-02-08", "2027-02-21"),
    ("Mazeretli Ders Kaydı Onayı", "Bahar Yarıyılı", "2027-02-15", "2027-02-21"),
    ("Tek Ders ve Azami Süre Sonu Sınavları", "Bahar Yarıyılı", "2027-06-21", "2027-07-04"),
    ("Tek Ders ve Azami Süre Sonu Sınavları", "Yaz Okulu", "2027-08-23", "2027-09-05"),
]
PLACES = {"oidb": "p_ogrenci_isleri", "kutuphane": "p_fuat_sezgin", "kariyer": "p_rektorluk",
          "muhendislik": "p_muhendislik", "iibf": "p_iibf", "edebiyat": "p_edebiyat"}
FACULTIES = {"muhendislik": ["muhendis"], "fen": ["fen fak", "fen edeb", "fende", "fizik", "kimya", "biyoloji", "matematik"],
             "iibf": ["iibf", "iktisat", "iktisadi", "isletme", "maliye"],
             "edebiyat": ["edebiyat", "tarih bol", "sosyoloji", "felsefe"]}


def main():
    for t in TOPICS:
        if t["id"] in TIPS:
            t["tip"] = TIPS[t["id"]]
    units = json.loads((SOURCE / "units.json").read_text(encoding="utf-8"))["units"]
    calendar = json.loads((SOURCE / "calendar.json").read_text(encoding="utf-8"))
    out = {
        "calendarNote": "Önlisans ve lisans takvimi; Tıp, Diş Hekimliği ve Açık/Uzaktan Öğretim hariç.",
        "calendarUrl": calendar["source_url"],
        "topics": TOPICS,
        "units": [{
            "id": u["id"], "name": u["name"], "address": u["address"], "phones": u["phones"],
            "email": u["email"], "hours": u["working_hours"],
            **({"placeId": PLACES[u["id"]]} if u["id"] in PLACES else {}),
            **({"keywords": FACULTIES[u["id"]]} if u["id"] in FACULTIES else {}),
        } for u in units],
        "calendar": [
            {"title": e["title"], "term": f'{y["year"]} {t["term"]}', "start": e["start_date"], "end": e["end_date"]}
            for y in calendar["academic_years"] for t in y["terms"] for e in t["events"]]
        + [{"title": t, "term": f"2026-2027 {term}", "start": a, "end": b} for t, term, a, b in EXTRA],
    }
    out["calendar"].sort(key=lambda e: e["start"])  # asistan sıradaki tarihi bu sırayla bulur
    OUT.write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")
    print(len(TOPICS), "konu", len(units), "birim", len(out["calendar"]), "tarih")


main()
