const testDeployment = async (address) => {
  let remainingAttempts = 5;
  let err;

  while (remainingAttempts > 0) {
    const response = await fetch(`${address}/health`).catch((error) => {
      remainingAttempts -= 1;
      err = error;
    });

    if (response) {
      if (response.status === 200) {
        console.log('Health check successful:', response.status);
        break;
      } else {
        err = response.status;
        remainingAttempts -= 1;
      }
    }

    console.log('Health check failed, retrying in 5 seconds...');
    await new Promise((resolve) => setTimeout(resolve, 5000));
  }

  if (remainingAttempts === 0) {
    throw `Health check failed: ${err}`;
  }

  const testSentences = [
    'Das hier ist ein Test.',
    'Das ist die perfekte Welle, das ist der perfekte Tag',
    'Eines Tages fällt dir auf, dass du neunundneunzig Prozent nicht brauchst.'
  ];

  const expectedResponses = [
    [
      { "text": "Das", "tag": "PDS", "case": "Nom" },
      { "text": "hier", "tag": "ADV", "case": "" },
      { "text": "ist", "tag": "VAFIN", "case": "" },
      { "text": "ein", "tag": "ART", "case": "Nom" },
      { "text": "Test", "tag": "NN", "case": "Nom" },
      { "text": ".", "tag": "$.", "case": "" }
    ],
    [
      { "text": "Das", "tag": "PDS", "case": "Nom" },
      { "text": "ist", "tag": "VAFIN", "case": "" },
      { "text": "die", "tag": "ART", "case": "Nom" },
      { "text": "perfekte", "tag": "ADJA", "case": "Nom" },
      { "text": "Welle", "tag": "NN", "case": "Nom" },
      { "text": ",", "tag": "$,", "case": "" },
      { "text": "das", "tag": "PDS", "case": "Nom" },
      { "text": "ist", "tag": "VAFIN", "case": "" },
      { "text": "der", "tag": "ART", "case": "Nom" },
      { "text": "perfekte", "tag": "ADJA", "case": "Nom" },
      { "text": "Tag", "tag": "NN", "case": "Nom" }
    ],
    [
      { "text": "Eines", "tag": "ART", "case": "Gen" },
      { "text": "Tages", "tag": "NN", "case": "Gen" },
      { "text": "fällt", "tag": "VVFIN", "case": "" },
      { "text": "dir", "tag": "PPER", "case": "" },
      { "text": "auf", "tag": "PTKVZ", "case": "" },
      { "text": ",", "tag": "$,", "case": "" },
      { "text": "dass", "tag": "KOUS", "case": "" },
      { "text": "du", "tag": "PPER", "case": "Nom" },
      { "text": "neunundneunzig", "tag": "CARD", "case": "" },
      { "text": "Prozent", "tag": "NN", "case": "" },
      { "text": "nicht", "tag": "PTKNEG", "case": "" },
      { "text": "brauchst", "tag": "VVFIN", "case": "" },
      { "text": ".", "tag": "$.", "case": "" }
    ]
  ];

  const spanishSentence = 'Esto es una prueba que funciona.';
  const spanishResponse = [
    { "text": "Esto", "tag": "PRON", "case": "" },
    { "text": "es", "tag": "AUX", "case": "" },
    { "text": "una", "tag": "DET", "case": "" },
    { "text": "prueba", "tag": "NOUN", "case": "" },
    { "text": "que", "tag": "PRON", "case": "" },
    { "text": "funciona", "tag": "VERB", "case": "" },
    { "text": ".", "tag": "PUNCT", "case": "" }
  ];

  for (const [lang, sentences, expected] of [
    ['de', testSentences, expectedResponses],
    ['es', [spanishSentence], [spanishResponse]]
  ]) {
    const getResponse = await fetch(`${address}/${lang}?s=${encodeURIComponent(sentences[0])}`);
    if (getResponse.status !== 200) {
      throw `Get ${lang} sentence failed: ${getResponse.status}`;
    }
    const getData = await getResponse.json();
    if (JSON.stringify(getData) !== JSON.stringify(expected[0])) {
      throw `Get ${lang}: expected ${JSON.stringify(expected[0])}, got ${JSON.stringify(getData)}`;
    }
    console.log(`Get ${lang} sentence successful`);

    const postResponse = await fetch(`${address}/${lang}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ s: sentences })
    });
    if (postResponse.status !== 200) {
      throw `Post ${lang} sentences failed: ${postResponse.status}`;
    }
    const postData = await postResponse.json();
    if (JSON.stringify(postData) !== JSON.stringify(expected)) {
      throw `Post ${lang}: expected ${JSON.stringify(expected)}, got ${JSON.stringify(postData)}`;
    }
    console.log(`Post ${lang} sentences successful`);
  }

  await fetch(`${address}/data/v1.2.0/all.json`).then(async (response) => {
    if (response.status === 200) {
      await response.json().then((data) => {
        if (data.length === 70926) {
          console.log('Get all data successful');
        } else {
          throw `Expected: 70926, got: ${data.length}`;
        }
      });
    } else {
      throw response.status;
    }
  }
  ).catch((error) => {
    throw `Get all data failed: ${error}`;
  });

  for (let i = 0; i < 71; i++) {
    await fetch(`${address}/data/v1.2.0/${i}.json`).then(async (response) => {
      if (response.status === 200) {
        await response.json().then((data) => {
          if (data.length === (i === 70 ? 926 : 1000)) {
            console.log(`Get data ${i} successful`);
          } else {
            throw `Expected: ${i === 70 ? 926 : 1000}, got: ${data.length}`;
          }
        });
      } else {
        throw response.status;
      }
    }).catch((error) => {
      throw `Get data ${i} failed: ${error}`;
    });
  }
}

const API_ADDRESS = process.argv[2];

if (!API_ADDRESS) {
  console.error('Please provide the API address as an argument.');
  process.exit(1);
}

testDeployment(API_ADDRESS).catch((error) => {
  console.error(API_ADDRESS, error);
  process.exit(1);
});