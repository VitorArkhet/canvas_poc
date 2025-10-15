import * as $canvas_poc from "./canvas_poc.mjs"

function on(eventName, decoder) {
  window.addEventListener(eventName, (e) => {
    decoder(e)    
  })
}

function getWidthAndHeightById(id) {
  try {
    window.getElementById(id)
  }
}
