"""表情圖層：python3 tools/living_portrait/faces.py <id> --input 產生輸入圖；不加 --input 由 live/faces/ 拆出各表情的臉部圖層。
頭部特寫與全身圖的換算：全身圖座標 = BOX 左上角 + 特寫座標 / 3。"""
import sys
from kit import *
BOX={"ludo":(385,70)}; N=360


def main():
    cid=sys.argv[1]; x,y=BOX[cid]; out=os.path.dirname(src(cid))+"/faces"; os.makedirs(out,exist_ok=True)
    if "--input" in sys.argv:
        i=cv2.imread(f"{os.path.dirname(src(cid))}/gemini/07_eyes.png"); k=i.shape[1]/W
        M=np.float32([[k/3,0,(x+1/6)*k],[0,k/3,(y+1/6)*k]])
        cv2.imwrite(out+"/00_head.png",cv2.warpAffine(i,M,(N*3,N*3),flags=cv2.INTER_CUBIC|cv2.WARP_INVERSE_MAP,borderMode=cv2.BORDER_REPLICATE))


if __name__=="__main__": main()
