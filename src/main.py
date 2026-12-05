from typing import List
from fastapi import FastAPI, HTTPException
from fastapi.staticfiles import StaticFiles
from spacy import load
from urllib.parse import unquote
from pydantic import BaseModel
class Item(BaseModel):
  s: List[str]

app = FastAPI()
de_nlp = load("de_core_news_md", disable=["parser", "lemmatizer", "attribute_ruler", "ner"])
es_nlp = load("es_core_news_md", disable=["parser", "lemmatizer", "attribute_ruler", "ner"])

def firstElem(arr):
  if len(arr) == 0:
    return ""
  return arr[0]

def token2obj(tok):
  return {
    "text": tok.text.strip(),
    "tag": tok.tag_,
    "case": firstElem(tok.morph.get("Case")),
  }

def get_tokens(doc):
  return [token2obj(tok) for tok in doc]

@app.get("/")
def read_root_default():
  raise HTTPException(status_code=400, detail="use s param and lang to analyze a text. E.g. /de?s=Das%20ist%20ein%20Test%2Cder%20funktioniert.")

@app.get("/{lang}")
def read_root(lang: str, s: str = None):
  if s is not None:
    if lang == "de":
      return get_tokens(de_nlp(unquote(s)))
    elif lang == "es":
      return get_tokens(es_nlp(unquote(s)))
    else:
      raise HTTPException(status_code=400, detail="unsupported language")
  
  raise HTTPException(status_code=400, detail="use s param to analyze a text")  

@app.post("/{lang}")
def read_root_post(lang: str, item: Item = None):
  if item is not None and item.s is not None:
    if lang == "de":
      return [get_tokens(d) for d in de_nlp.pipe([unquote(x) for x in item.s])]
    elif lang == "es":
      return [get_tokens(d) for d in es_nlp.pipe([unquote(x) for x in item.s])]
    else:
      raise HTTPException(status_code=400, detail="unsupported language")
  
  raise HTTPException(status_code=400, detail="use s body data key to analyze a list of texts")  

app.mount("/data", StaticFiles(directory="./data"), name="data")

@app.get("/health")
def health():
  return {"status": "ok"}