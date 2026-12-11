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
    'Mixed / Crossbreed',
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
    'Mixed',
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
    'Mixed',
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
  ],
  'other': [],
};

/// Returns breed choices for [species] (case-insensitive).
List<String> breedsForSpecies(String species) {
  return breedsBySpecies[species.trim().toLowerCase()] ?? const [];
}

/// Filters breed choices for [species] by [query] (case-insensitive substring).
List<String> filterBreeds(String species, String query) {
  final options = breedsForSpecies(species);
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return options;
  return options.where((b) => b.toLowerCase().contains(q)).toList();
}
