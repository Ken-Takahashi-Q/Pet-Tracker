/// Curated, deduplicated breed presets grouped by normalized species key.
const Map<String, List<String>> breedsBySpecies = {
  'dog': [
    'Golden Retriever',
    'Labrador Retriever',
    'Poodle',
    'French Bulldog',
    'Pomeranian',
    'Shiba Inu',
    'Pembroke Welsh Corgi',
    'Chihuahua',
    'Beagle',
    'Dachshund',
    'Siberian Husky',
    'German Shepherd',
    'Shih Tzu',
    'Maltese',
    'Pug',
    'Yorkshire Terrier',
    'Border Collie',
    'Australian Shepherd',
    'Bichon Frise',
    'Jack Russell Terrier',
    'Samoyed',
    'Alaskan Malamute',
    'Miniature Schnauzer',
    'Cocker Spaniel',
    'Boston Terrier',
    'Boxer',
    'Rottweiler',
    'Doberman Pinscher',
    'Thai Bangkaew',
    'Thai Ridgeback',
    'Thai Village Dog',
    'American Staffordshire Terrier',
    'Staffordshire Bull Terrier',
    'Bull Terrier',
    'Cavalier King Charles Spaniel',
    'English Springer Spaniel',
    'English Cocker Spaniel',
    'Australian Cattle Dog',
    'Belgian Malinois',
    'Border Terrier',
    'West Highland White Terrier',
    'Wire Fox Terrier',
    'Miniature Pinscher',
    'Italian Greyhound',
    'Whippet',
    'Greyhound',
    'Great Dane',
    'Saint Bernard',
    'Bernese Mountain Dog',
    'Newfoundland',
    'Akita',
    'Chow Chow',
    'Shar Pei',
    'Dalmatian',
    'Weimaraner',
    'Vizsla',
    'Rhodesian Ridgeback',
    'Bullmastiff',
    'Cane Corso',
    'American Bully',
    'Mixed / Crossbreed',
    'Other / Not listed',
  ],
  'cat': [
    'Domestic Shorthair',
    'Domestic Longhair',
    'British Shorthair',
    'Scottish Fold',
    'Persian',
    'Ragdoll',
    'Maine Coon',
    'Siamese',
    'Bengal',
    'Sphynx',
    'Abyssinian',
    'American Shorthair',
    'Russian Blue',
    'Munchkin',
    'Exotic Shorthair',
    'Burmese',
    'Korat',
    'Khao Manee',
    'Wichien Maat',
    'Suphalak',
    'Korn Ja',
    'American Curl',
    'Turkish Angora',
    'Turkish Van',
    'Norwegian Forest Cat',
    'Birman',
    'Oriental Shorthair',
    'Devon Rex',
    'Cornish Rex',
    'Manx',
    'Japanese Bobtail',
    'Singapura',
    'Tonkinese',
    'Somali',
    'Chartreux',
    'Himalayan',
    'Mixed',
    'Other / Not listed',
  ],
  'rabbit': [
    'Holland Lop',
    'Netherland Dwarf',
    'Mini Rex',
    'Lionhead',
    'Mini Lop',
    'Flemish Giant',
    'Angora',
    'Dutch',
    'Rex',
    'English Lop',
    'French Lop',
    'English Angora',
    'French Angora',
    'American Fuzzy Lop',
    'Jersey Wooly',
    'Polish',
    'Harlequin',
    'Himalayan',
    'Californian',
    'Checkered Giant',
    'English Spot',
    'Mixed',
    'Other / Not listed',
  ],
  'bird': [
    'Budgerigar / Parakeet',
    'Cockatiel',
    'Lovebird',
    'Sun Conure',
    'Green-Cheeked Conure',
    'African Grey Parrot',
    'Macaw',
    'Canary',
    'Finch',
    'Cockatoo',
    'Quaker Parrot',
    'Parrotlet',
    'Indian Ringneck Parakeet',
    'Alexandrine Parakeet',
    'Eclectus Parrot',
    'Pionus Parrot',
    'Senegal Parrot',
    'Green-Winged Macaw',
    'Blue-and-Gold Macaw',
    'Scarlet Macaw',
    'Galah',
    'African Lovebird',
    'Fischer’s Lovebird',
    'Zebra Finch',
    'Gouldian Finch',
    'Society Finch',
    'Java Sparrow',
    'Diamond Dove',
    'Other / Not listed',
  ],
  'hamster': [
    'Syrian',
    'Roborovski',
    'Winter White',
    'Campbell’s Dwarf',
    'Chinese',
    'Teddy Bear',
    'Mixed',
    'Other / Not listed',
  ],
  'fish': [
    'Betta',
    'Goldfish',
    'Koi',
    'Guppy',
    'Molly',
    'Platy',
    'Neon Tetra',
    'Angelfish',
    'Discus',
    'Flowerhorn',
    'Oscar',
    'Arowana',
    'Corydoras',
    'Pleco',
    'Clownfish',
    'Other / Not listed',
  ],
  'other': [],
};

/// Thai display names for breed presets.
///
/// Keep the English preset as the stored value. Use [breedDisplayName] only
/// when rendering a choice so changing the app language never changes stored
/// pet data.
const Map<String, String> thaiBreedNames = {
  'Golden Retriever': 'โกลเด้น รีทรีฟเวอร์',
  'Labrador Retriever': 'ลาบราดอร์ รีทรีฟเวอร์',
  'Poodle': 'พุดเดิ้ล',
  'French Bulldog': 'เฟรนช์ บูลด็อก',
  'Pomeranian': 'ปอมเมอเรเนียน',
  'Shiba Inu': 'ชิบะอินุ',
  'Pembroke Welsh Corgi': 'เพมโบรก เวลช์ คอร์กี้',
  'Chihuahua': 'ชิวาวา',
  'Beagle': 'บีเกิล',
  'Dachshund': 'ดัชชุน',
  'Siberian Husky': 'ไซบีเรียน ฮัสกี',
  'German Shepherd': 'เยอรมันเชเพิร์ด',
  'Shih Tzu': 'ชิสุ',
  'Maltese': 'มอลทีส',
  'Pug': 'ปั๊ก',
  'Yorkshire Terrier': 'ยอร์กเชียร์ เทอร์เรีย',
  'Border Collie': 'บอร์เดอร์ คอลลี่',
  'Australian Shepherd': 'ออสเตรเลียน เชเพิร์ด',
  'Bichon Frise': 'บิชอง ฟริเซ่',
  'Jack Russell Terrier': 'แจ็ก รัสเซลล์ เทอร์เรีย',
  'Samoyed': 'ซามอยด์',
  'Alaskan Malamute': 'อลาสกัน มาลามิวท์',
  'Miniature Schnauzer': 'มิเนเจอร์ ชเนาเซอร์',
  'Cocker Spaniel': 'ค็อกเกอร์ สแปเนียล',
  'Boston Terrier': 'บอสตัน เทอร์เรีย',
  'Boxer': 'บ็อกเซอร์',
  'Rottweiler': 'ร็อตไวเลอร์',
  'Doberman Pinscher': 'โดเบอร์แมน พินเชอร์',
  'Thai Bangkaew': 'ไทยบางแก้ว',
  'Thai Ridgeback': 'ไทยหลังอาน',
  'Thai Village Dog': 'สุนัขไทยพื้นบ้าน',
  'American Staffordshire Terrier': 'อเมริกัน สแตฟฟอร์ดเชียร์ เทอร์เรีย',
  'Staffordshire Bull Terrier': 'สแตฟฟอร์ดเชียร์ บูล เทอร์เรีย',
  'Bull Terrier': 'บูล เทอร์เรีย',
  'Cavalier King Charles Spaniel': 'คาวาเลียร์ คิง ชาลส์ สแปเนียล',
  'English Springer Spaniel': 'อิงลิช สปริงเกอร์ สแปเนียล',
  'English Cocker Spaniel': 'อิงลิช ค็อกเกอร์ สแปเนียล',
  'Australian Cattle Dog': 'ออสเตรเลียน แคทเทิลด็อก',
  'Belgian Malinois': 'เบลเยียน มาลินอยส์',
  'Border Terrier': 'บอร์เดอร์ เทอร์เรีย',
  'West Highland White Terrier': 'เวสต์ไฮแลนด์ไวต์เทอร์เรีย',
  'Wire Fox Terrier': 'ไวร์ ฟ็อกซ์ เทอร์เรีย',
  'Miniature Pinscher': 'มิเนเจอร์ พินเชอร์',
  'Italian Greyhound': 'อิตาเลียน เกรย์ฮาวด์',
  'Whippet': 'วิปเพ็ต',
  'Greyhound': 'เกรย์ฮาวด์',
  'Great Dane': 'เกรทเดน',
  'Saint Bernard': 'เซนต์เบอร์นาร์ด',
  'Bernese Mountain Dog': 'เบอร์นีส เมาน์เทนด็อก',
  'Newfoundland': 'นิวฟันด์แลนด์',
  'Akita': 'อาคิตะ',
  'Chow Chow': 'เชาเชา',
  'Shar Pei': 'ชาร์เป่ย',
  'Dalmatian': 'ดัลเมเชียน',
  'Weimaraner': 'ไวมาราเนอร์',
  'Vizsla': 'วิซสลา',
  'Rhodesian Ridgeback': 'โรดีเซียน ริดจ์แบ็ก',
  'Bullmastiff': 'บูลมาสทิฟฟ์',
  'Cane Corso': 'เคนคอร์โซ',
  'American Bully': 'อเมริกัน บูลลี่',
  'Mixed / Crossbreed': 'พันธุ์ผสม',
  'Domestic Shorthair': 'แมวบ้านขนสั้น',
  'Domestic Longhair': 'แมวบ้านขนยาว',
  'British Shorthair': 'บริติช ชอร์ตแฮร์',
  'Scottish Fold': 'สก็อตติช โฟลด์',
  'Persian': 'เปอร์เซีย',
  'Ragdoll': 'แร็กดอลล์',
  'Maine Coon': 'เมนคูน',
  'Siamese': 'วิเชียรมาศ',
  'Bengal': 'เบงกอล',
  'Sphynx': 'สฟิงซ์',
  'Abyssinian': 'อะบิสซิเนียน',
  'American Shorthair': 'อเมริกัน ชอร์ตแฮร์',
  'Russian Blue': 'รัสเซียนบลู',
  'Munchkin': 'มันช์กิ้น',
  'Exotic Shorthair': 'เอ็กโซติก ชอร์ตแฮร์',
  'Burmese': 'เบอร์มีส',
  'Korat': 'โคราช',
  'Khao Manee': 'ขาวมณี',
  'Wichien Maat': 'วิเชียรมาศ',
  'Suphalak': 'ศุภลักษณ์',
  'Korn Ja': 'โกญจา',
  'American Curl': 'อเมริกัน เคิร์ล',
  'Turkish Angora': 'เตอร์กิช แองโกรา',
  'Turkish Van': 'เตอร์กิชแวน',
  'Norwegian Forest Cat': 'นอร์วีเจียน ฟอเรสต์แคต',
  'Birman': 'เบอร์แมน',
  'Oriental Shorthair': 'โอเรียนทัล ชอร์ตแฮร์',
  'Devon Rex': 'เดวอน เร็กซ์',
  'Cornish Rex': 'คอร์นิช เร็กซ์',
  'Manx': 'แมงซ์',
  'Japanese Bobtail': 'เจแปนนีส บ็อบเทล',
  'Singapura': 'สิงคะปุระ',
  'Tonkinese': 'ตองกินีส',
  'Somali': 'โซมาลี',
  'Chartreux': 'ชาร์เทรอซ์',
  'Himalayan': 'หิมาลายัน',
  'Holland Lop': 'ฮอลแลนด์ ลอป',
  'Netherland Dwarf': 'เนเธอร์แลนด์ ดวอร์ฟ',
  'Mini Rex': 'มินิ เร็กซ์',
  'Lionhead': 'ไลอ้อนเฮด',
  'Mini Lop': 'มินิ ลอป',
  'Flemish Giant': 'เฟลมิช ไจแอนท์',
  'Angora': 'แองโกรา',
  'Dutch': 'ดัตช์',
  'English Lop': 'อิงลิช ลอป',
  'French Lop': 'เฟรนช์ ลอป',
  'English Angora': 'อิงลิช แองโกรา',
  'French Angora': 'เฟรนช์ แองโกรา',
  'American Fuzzy Lop': 'อเมริกัน ฟัซซี ลอป',
  'Jersey Wooly': 'เจอร์ซีย์ วูลลี',
  'Polish': 'โปลิช',
  'Harlequin': 'ฮาร์เลควิน',
  'Californian': 'แคลิฟอร์เนียน',
  'Checkered Giant': 'เช็กเคอร์ด ไจแอนท์',
  'English Spot': 'อิงลิช สปอต',
  'Budgerigar / Parakeet': 'นกหงส์หยก',
  'Cockatiel': 'นกค็อกคาเทล',
  'Lovebird': 'นกเลิฟเบิร์ด',
  'Sun Conure': 'นกซันคอนัวร์',
  'Green-Cheeked Conure': 'นกกรีนชีคคอนัวร์',
  'African Grey Parrot': 'นกแก้วแอฟริกันเกรย์',
  'Macaw': 'นกมาคอว์',
  'Canary': 'นกคีรีบูน',
  'Finch': 'นกฟินช์',
  'Cockatoo': 'นกกระตั้ว',
  'Quaker Parrot': 'นกแก้วเควกเกอร์',
  'Parrotlet': 'นกแก้วพาร์รอตเล็ต',
  'Indian Ringneck Parakeet': 'นกแก้วริงเน็กอินเดีย',
  'Alexandrine Parakeet': 'นกแก้วอเล็กซานดรีน',
  'Eclectus Parrot': 'นกแก้วอีเล็กตัส',
  'Pionus Parrot': 'นกแก้วไพโอนัส',
  'Senegal Parrot': 'นกแก้วเซเนกัล',
  'Green-Winged Macaw': 'นกมาคอว์ปีกเขียว',
  'Blue-and-Gold Macaw': 'นกมาคอว์น้ำเงินทอง',
  'Scarlet Macaw': 'นกมาคอว์แดง',
  'Galah': 'นกกาลาห์',
  'African Lovebird': 'นกเลิฟเบิร์ดแอฟริกัน',
  'Fischer’s Lovebird': 'นกเลิฟเบิร์ดฟิชเชอร์',
  'Zebra Finch': 'นกฟินช์ม้าลาย',
  'Gouldian Finch': 'นกฟินช์กูลเดียน',
  'Society Finch': 'นกฟินช์สังคม',
  'Java Sparrow': 'นกกระจาบชวา',
  'Diamond Dove': 'นกเขาชวา',
  'Syrian': 'ซีเรียน',
  'Roborovski': 'โรโบรอฟสกี้',
  'Winter White': 'วินเทอร์ไวท์',
  'Campbell’s Dwarf': 'แคมป์เบลล์',
  'Chinese': 'ไชนีส',
  'Teddy Bear': 'เท็ดดี้แบร์',
  'Betta': 'ปลากัด',
  'Goldfish': 'ปลาทอง',
  'Koi': 'ปลาคาร์ปญี่ปุ่น',
  'Guppy': 'ปลาหางนกยูง',
  'Molly': 'ปลาสอด',
  'Platy': 'ปลาเพลที',
  'Neon Tetra': 'ปลานีออน',
  'Angelfish': 'ปลาเทวดา',
  'Discus': 'ปลาปอมปาดัวร์',
  'Flowerhorn': 'ปลาหมอสีครอสบรีด',
  'Oscar': 'ปลาออสการ์',
  'Arowana': 'ปลาอะโรวาน่า',
  'Corydoras': 'ปลาแพะ',
  'Pleco': 'ปลาซักเกอร์',
  'Clownfish': 'ปลาการ์ตูน',
  'Other': 'อื่น ๆ',
  'Mixed': 'พันธุ์ผสม',
};

/// Returns a localized display label while retaining the English [breed]
/// value for storage.
String breedDisplayName(String breed, {required bool isThai}) {
  if (!isThai) return breed;
  return thaiBreedNames[breed] ?? breed;
}

bool _isMixedBreed(String breed) =>
    breed == 'Mixed' || breed == 'Mixed / Crossbreed';

bool _isOtherBreed(String breed) => breed == 'Other / Not listed';

bool _isThaiPreposedVowel(int codeUnit) =>
    codeUnit == 0x0E40 || // เ
    codeUnit == 0x0E41 || // แ
    codeUnit == 0x0E42 || // โ
    codeUnit == 0x0E43 || // ใ
    codeUnit == 0x0E44; // ไ

bool _isThaiConsonant(int codeUnit) => codeUnit >= 0x0E01 && codeUnit <= 0x0E2E;

bool _isThaiCombiningMark(int codeUnit) =>
    codeUnit == 0x0E31 ||
    (codeUnit >= 0x0E34 && codeUnit <= 0x0E3A) ||
    (codeUnit >= 0x0E47 && codeUnit <= 0x0E4E);

String _thaiSortKey(String text) {
  final units = text.trim().codeUnits;
  final reordered = <int>[];
  for (var i = 0; i < units.length; i++) {
    final c = units[i];
    if (_isThaiPreposedVowel(c) &&
        i + 1 < units.length &&
        _isThaiConsonant(units[i + 1])) {
      reordered.add(units[i + 1]);
      reordered.add(c);
      i++;
    } else {
      reordered.add(c);
    }
  }
  final primary = StringBuffer();
  final full = String.fromCharCodes(reordered);
  for (final c in reordered) {
    if (_isThaiCombiningMark(c) || _isThaiPreposedVowel(c) || c == 0x0020) {
      continue;
    }
    primary.writeCharCode(c);
  }
  return '${primary.toString()}\u0000$full';
}

/// Returns breed choices for [species] (case-insensitive).
List<String> breedsForSpecies(String species) {
  return breedsBySpecies[species.trim().toLowerCase()] ?? const [];
}

/// Returns breed choices for [species] sorted A-Z (English) or ก-ฮ (Thai),
/// always placing Mixed / Crossbreed and Other / Not listed at the end.
List<String> sortedBreedsForSpecies(String species, {required bool isThai}) {
  final raw = breedsForSpecies(species);
  if (raw.isEmpty) return const [];

  final normal = <String>[];
  final mixed = <String>[];
  final other = <String>[];

  for (final b in raw) {
    if (_isOtherBreed(b)) {
      other.add(b);
    } else if (_isMixedBreed(b)) {
      mixed.add(b);
    } else {
      normal.add(b);
    }
  }

  normal.sort((a, b) {
    if (isThai) {
      final ka = _thaiSortKey(breedDisplayName(a, isThai: true));
      final kb = _thaiSortKey(breedDisplayName(b, isThai: true));
      return ka.compareTo(kb);
    }
    return a.toLowerCase().compareTo(b.toLowerCase());
  });

  return <String>[...normal, ...mixed, ...other];
}

/// Filters sorted breed choices for [species] by [query] (matching either
/// English or Thai names).
List<String> filterBreeds(String species, String query, {bool isThai = false}) {
  final options = sortedBreedsForSpecies(species, isThai: isThai);
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return options;
  return options.where((b) {
    final en = b.toLowerCase();
    final th = breedDisplayName(b, isThai: true).toLowerCase();
    return en.contains(q) || th.contains(q);
  }).toList();
}
