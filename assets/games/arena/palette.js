'use strict';
// One local job per mirror pairing. Only the finished texture crosses back.
async function recolor(url){
  // Same bundled WebView asset as the fighter, served over app loopback.
  const response=await fetch(url);
  const image=await createImageBitmap(await response.blob());
  const sheet=new OffscreenCanvas(image.width,image.height);
  const ctx=sheet.getContext('2d',{willReadFrequently:true});
  ctx.drawImage(image,0,0);
  image.close();
  // RGB matrix for the original hue-rotate(100deg). Preserve the alpha
  // edges of the sprite as well as all sixteen animation cells.
  const pixels=ctx.getImageData(0,0,sheet.width,sheet.height);
  const data=pixels.data;
  for(let i=0;i<data.length;i+=4){
    if(!data[i+3])continue;
    const r=data[i],g=data[i+1],b=data[i+2];
    data[i]  =-.13343*r+.13502*g+.99840*b;
    data[i+1]= .39081*r+.80338*g-.19420*b;
    data[i+2]=-.52506*r+1.54330*g-.01824*b;
  }
  ctx.putImageData(pixels,0,0);
  return sheet.transferToImageBitmap();
}
self.onmessage=({data})=>{
  recolor(data).then(bitmap=>self.postMessage(bitmap,[bitmap]),()=>self.postMessage(null));
};
