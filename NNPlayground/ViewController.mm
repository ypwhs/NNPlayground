//
//  ViewController.m
//  NNPlayground
//
//  Created by 杨培文 on 16/4/21.
//  Copyright © 2016年 杨培文. All rights reserved.
//

#import "ViewController.h"
#import "AppDelegate.h"
#include <atomic>

using namespace std;

@interface NNPNodeRenderSnapshot : NSObject
@property (nonatomic, strong) CALayer *nodeLayer;
@property (nonatomic, strong) CALayer *shadowLayer;
@property (nonatomic, strong) CAShapeLayer *triangleLayer;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic) BOOL shouldUpdateVisibility;
@property (nonatomic) BOOL isActive;
@end

@implementation NNPNodeRenderSnapshot
@end

@interface NNPLinkRenderSnapshot : NSObject
@property (nonatomic, strong) CAShapeLayer *curveLayer;
@property (nonatomic) CGFloat lineWidth;
@property (nonatomic, strong) UIColor *strokeColor;
@end

@implementation NNPLinkRenderSnapshot
@end

static dispatch_queue_t trainingQueue(void) {
    static dispatch_queue_t queue = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_queue_attr_t attr = dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0);
        queue = dispatch_queue_create("com.nnplayground.training", attr);
    });
    return queue;
}

static CGColorSpaceRef sharedExportRGBColorSpace(void) {
    static CGColorSpaceRef colorSpace = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        colorSpace = CGColorSpaceCreateDeviceRGB();
    });
    return colorSpace;
}

@interface ViewController ()
@property (nonatomic) CGSize lastNodeLayoutSize;
@property (nonatomic) CGRect lastHeatMapLayoutFrame;
@property (nonatomic) BOOL didFinishInitialLayout;
@property (nonatomic, strong) UIStackView *controlStack;
@property (nonatomic, strong) UIButton *drawDatasetButton;
@property (nonatomic) BOOL isCustomDatasetActive;
@property (nonatomic) BOOL pendingCustomEditorPresentation;
@end

@implementation ViewController

//**************************** Thread ***************************
- (void)xiancheng:(dispatch_block_t)code{
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), code);
}

- (void)ui:(dispatch_block_t)code{
    dispatch_async(dispatch_get_main_queue(), code);
}

//*************************** Network ***************************
int * networkShape = new int[3]{2, 4, 1};
int layers = 3;
double learningRate = 0.03;
double regularizationRate = 0;
auto activation = Tanh;
auto regularization = None;

Network * network = new Network(networkShape, layers, activation, regularization);
NSLock * networkLock = [[NSLock alloc] init];

bool discretize = false;
- (void)buildInputImage{
    //创建input图像
    vector<Node*> &inputLayer = *network->network[0];
    if (inputLayer.size() < 2) return;
    for(int j = 0; j < 100; j++){
        double yVal = (j - 50.0)/50*6;
        for(int i = 0; i < 100; i++){
            inputLayer[0]->updateBitmapPixel(i, j, (i - 50.0)/50*6, discretize);
            inputLayer[1]->updateBitmapPixel(i, j, yVal, discretize);
        }
    }
}

//初始化神经网络
- (void)resetNetwork{
    [networkLock lock];
    epoch = 0;
    lastEpoch = 0;
    Network * oldNetwork = network;
    network = new Network(networkShape, layers, activation, regularization);
    [self buildInputImage];
    [networkLock unlock];
    
    [self initNodeLayer];
    
    [networkLock lock];
    //计算loss
    double loss = 0;
    for (int i = 0; i < testNum; i++) {
        inputs[0] = testx1[i];
        inputs[1] = testx2[i];
        double output = network->forwardProp(inputs, 2);
        loss += 0.5 * pow(output - testy[i], 2);
    }
    testLoss = testNum > 0 ? loss/testNum : 0;
    
    loss = 0;
    for (int i = 0; i < trainNum; i++) {
        inputs[0] = trainx1[i];
        inputs[1] = trainx2[i];
        double output = network->forwardProp(inputs, 2);
        loss += 0.5 * pow(output - trainy[i], 2);
    }
    trainLoss = trainNum > 0 ? loss/trainNum : 0;
    
    delete oldNetwork;
    [networkLock unlock];
    
    [_heatMap setData:trainx1 x2:trainx2 y:trainy size:trainNum];
    if(isShowTestData)[_heatMap setTestData:testx1 x2:testx2 y:testy size:testNum];
    
    [self updateLabel];
    
}


//**************************** Inputs ***************************
const int DATA_NUM = 500;
const int MAX_DATA_NUM = 1000;
double inputs[] = {1, 1};
double * rawx1 = new double[MAX_DATA_NUM];
double * rawx2 = new double[MAX_DATA_NUM];
double * rawy = new double[MAX_DATA_NUM];
double noise = 0;
vector<double> customRawX1;
vector<double> customRawX2;
vector<double> customRawY;

#define π 3.1415926

double normalRandom(double mean, double variance){
    double v1, v2, s;
    do {
        v1 = drand(-1, 1);
        v2 = drand(-1, 1);
        s = v1 * v1 + v2 * v2;
    } while (s > 1);
    
    double result = sqrt(-2 * log(s) / s) * v1;
    return mean + variance * result;
}

void dataset_circle(){
    for(int i = 0; i < DATA_NUM; i++){
        double r;
        if(i < DATA_NUM/2)r = drand(0.7, 0.9);
        else r = drand(0, 0.5);
        double dir = drand(0, 2*π);
        rawx1[i] = r*cos(dir);
        rawx2[i] = r*sin(dir);
        double noisex1 = drand(-1, 1) * noise + rawx1[i];
        double noisex2 = drand(-1, 1) * noise + rawx2[i];
        rawy[i] = (noisex1*noisex1 + noisex2*noisex2)<0.25? 1 : -1;
    }
}

void dataset_twoGaussData(){
    for(int i = 0; i < DATA_NUM; i++){
        rawy[i] = i >= DATA_NUM/2 ? 1 : -1;
        double variance = 0.14 + noise*0.5;
        rawx1[i] = normalRandom(rawy[i] * 0.4, variance);
        rawx2[i] = normalRandom(rawy[i] * 0.4, variance);
    }
}

void dataset_xor(){
    double padding = 0.05;
    for(int i = 0; i < DATA_NUM; i++){
        rawx1[i] = drand(-0.8, 0.8);
        rawx2[i] = drand(-0.8, 0.8);
        rawx1[i] += rawx1[i]>0 ? padding : -padding;
        rawx2[i] += rawx2[i]>0 ? padding : -padding;
        double noisex1 = drand(-1, 1) * noise + rawx1[i];
        double noisex2 = drand(-1, 1) * noise + rawx2[i];
        rawy[i] = noisex1*noisex2 > 0 ? 1 : -1;
    }
}

void dataset_spiral(){
    double deltaT = 0;
    for (int i = 0; i < DATA_NUM/2; i++) {
        double n = DATA_NUM/2;
        double r = (double)i / n * 0.8;
        double t = 1.75 * i / n * 2 * π + deltaT;
        rawx1[i] = r * sin(t) + drand(-1, 1)/6 * noise;
        rawx2[i] = r * cos(t) + drand(-1, 1)/6 * noise;
        rawy[i] = 1;
    }
    deltaT = π;
    for (int i = 0; i < DATA_NUM/2; i++) {
        double n = DATA_NUM/2;
        double r = (double)i / n * 0.8;
        double t = 1.75 * i / n * 2 * π + deltaT;
        rawx1[i+DATA_NUM/2] = r * sin(t) + drand(-1, 1)/6 * noise;
        rawx2[i+DATA_NUM/2] = r * cos(t) + drand(-1, 1)/6 * noise;
        rawy[i+DATA_NUM/2] = -1;
    }
}

double * trainx1 = new double[MAX_DATA_NUM];
double * trainx2 = new double[MAX_DATA_NUM];
double * trainy = new double[MAX_DATA_NUM];
double * testx1 = new double[MAX_DATA_NUM];
double * testx2 = new double[MAX_DATA_NUM];
double * testy = new double[MAX_DATA_NUM];
double ratioOfTrainingData = 0.5;

int trainNum = 0;
int testNum = 0;
double lastRatio = 0.5, lastNoise = 0;
enum Dataset{Circle, Xor, TwoGaussian, Spiral, Custom};
Dataset dataset = Circle;

static double clampCoord(double value) {
    if (value < -0.99) return -0.99;
    if (value > 0.99) return 0.99;
    return value;
}

static void shuffleIndices(vector<int> &indices) {
    int count = (int)indices.size();
    for (int i = count - 1; i > 0; i--) {
        int r = (int)floor(drand(0, i + 1));
        if (r > i) r = i;
        swap(indices[i], indices[r]);
    }
}

static void shuffleSamples(double *x1, double *x2, double *y, int count) {
    for (int i = count - 1; i > 0; i--) {
        int r = (int)floor(drand(0, i + 1));
        if (r > i) r = i;
        swap(x1[i], x1[r]);
        swap(x2[i], x2[r]);
        swap(y[i], y[r]);
    }
}

- (void)updateDataset{
    [self pauseTraining];
    [networkLock lock];
    
    if (dataset == Custom && customRawX1.size() < 2) {
        dataset = Circle;
    }
    
    if (dataset == Custom) {
        int total = (int)min((size_t)MAX_DATA_NUM, customRawX1.size());
        vector<int> posIdx;
        vector<int> negIdx;
        for (int i = 0; i < total; i++) {
            double jitter1 = noise > 0 ? drand(-1, 1) / 6.0 * noise : 0.0;
            double jitter2 = noise > 0 ? drand(-1, 1) / 6.0 * noise : 0.0;
            rawx1[i] = clampCoord(customRawX1[i] + jitter1);
            rawx2[i] = clampCoord(customRawX2[i] + jitter2);
            rawy[i] = customRawY[i] > 0 ? 1.0 : -1.0;
            if (rawy[i] > 0) {
                posIdx.push_back(i);
            } else {
                negIdx.push_back(i);
            }
        }
        
        // 按类别分层洗牌与切分，确保小样本下每类尽量同时覆盖训练与测试集
        shuffleIndices(posIdx);
        shuffleIndices(negIdx);
        trainNum = 0;
        testNum = 0;
        auto splitGroup = [&](const vector<int> &group) {
            int n = (int)group.size();
            if (n == 0) return;
            int nTrain = n == 1 ? 1 : (int)llround(ratioOfTrainingData * n);
            if (n >= 2) {
                if (nTrain < 1) nTrain = 1;
                if (nTrain > n - 1) nTrain = n - 1;
            }
            for (int i = 0; i < nTrain; i++) {
                int src = group[i];
                trainx1[trainNum] = rawx1[src];
                trainx2[trainNum] = rawx2[src];
                trainy[trainNum] = rawy[src];
                trainNum++;
            }
            for (int i = nTrain; i < n; i++) {
                int src = group[i];
                testx1[testNum] = rawx1[src];
                testx2[testNum] = rawx2[src];
                testy[testNum] = rawy[src];
                testNum++;
            }
        };
        splitGroup(posIdx);
        splitGroup(negIdx);
        shuffleSamples(trainx1, trainx2, trainy, trainNum);
        shuffleSamples(testx1, testx2, testy, testNum);
    } else {
        switch (dataset) {
            case Circle: {
                dataset_circle();
                break;
            }
            case Xor: {
                dataset_xor();
                break;
            }
            case TwoGaussian: {
                dataset_twoGaussData();
                break;
            }
            case Spiral: {
                dataset_spiral();
                break;
            }
            case Custom:
                break;
        }
        
        shuffleSamples(rawx1, rawx2, rawy, DATA_NUM);
        
        trainNum = ratioOfTrainingData * DATA_NUM;
        testNum = DATA_NUM - trainNum;
        for(int i = 0; i < trainNum; i++){
            trainx1[i] = rawx1[i];
            trainx2[i] = rawx2[i];
            trainy[i] = rawy[i];
        }
        
        for(int i = 0; i < testNum; i++){
            testx1[i] = rawx1[trainNum + i];
            testx2[i] = rawx2[trainNum + i];
            testy[i] = rawy[trainNum + i];
        }
    }
    [networkLock unlock];
    
    self.isCustomDatasetActive = (dataset == Custom);
    [self updateDrawDatasetButtonStyle];
    [self reset];
}

- (void) reset{
    [self pauseTraining];
    [networkLock lock];
    [networkLock unlock];
    [self ui:^{
        [self->_lossView clearData];
    }];
    [self resetNetwork];
}

bool isSpeedUp = false;
- (IBAction)speedUp:(AccelerateButton *)sender {
    [networkLock lock];
    if(isSpeedUp){
        _speedUpLabel.hidden = true;
        trainBatch = 1;
    }else{
        _speedUpLabel.hidden = false;
        trainBatch = 10;
    }
    isSpeedUp = !isSpeedUp;
    [networkLock unlock];
}

//*************************** Heatmap ***************************

UIImage * image;
- (void) getHeatData{
    [networkLock lock];

    double localInputs[2] = {0, 0};
    bool useDiscretize = discretize;
    //用100*100网络获取每个结点的输出
    for(int j = 0; j < 100; j++){
        localInputs[1] = (j - 50.0)/50.0;
        for(int i = 0; i < 100; i++){
            localInputs[0] = (i - 50.0)/50.0;
            network->forwardProp(localInputs, 2, i, j, useDiscretize);
        }
    }

    int netLayers = network->numLayers;
    UIImage *outputImage = nil;
    NSMutableArray<NNPNodeRenderSnapshot *> *nodeSnapshots = [NSMutableArray array];
    NSMutableArray<NNPLinkRenderSnapshot *> *linkSnapshots = [NSMutableArray array];

    if (netLayers > 0 && !network->network[netLayers - 1]->empty()) {
        Node *outputNode = (*network->network[netLayers - 1])[0];
        outputImage = outputNode->getImage();
    }

    for (int i = 0; i < netLayers - 1; i++) {
        int layerNodeCount = (int)network->network[i]->size();
        for (int j = 0; j < layerNodeCount; j++) {
            Node *node = (*network->network[i])[j];
            NNPNodeRenderSnapshot *nodeSnap = [[NNPNodeRenderSnapshot alloc] init];
            nodeSnap.nodeLayer = node->nodeLayer;
            nodeSnap.shadowLayer = node->shadowLayer;
            nodeSnap.triangleLayer = node->triangleLayer;
            nodeSnap.image = node->getImage();
            nodeSnap.shouldUpdateVisibility = (netLayers < 5 && i > 0);
            if (nodeSnap.shouldUpdateVisibility) {
                nodeSnap.isActive = node->isVisuallyActive();
            }
            [nodeSnapshots addObject:nodeSnap];

            for (size_t k = 0; k < node->outputs.size(); k++) {
                Link *link = node->outputs[k];
                CGFloat width = fabs(link->weight);
                if (width < 0.5) width = 0.5;
                if (width > 4.0) width = 4.0;
                unsigned int color = getColor(-link->weight);
                NNPLinkRenderSnapshot *linkSnap = [[NNPLinkRenderSnapshot alloc] init];
                linkSnap.curveLayer = link->curveLayer;
                linkSnap.lineWidth = width;
                linkSnap.strokeColor = [UIColor colorWithRed:(color & 0xFF) / 256.0
                                                       green:((color >> 8) & 0xFF) / 256.0
                                                        blue:((color >> 16) & 0xFF) / 256.0
                                                       alpha:1.0];
                [linkSnapshots addObject:linkSnap];
            }
        }
    }

    [networkLock unlock];

    __weak typeof(self) weakSelf = self;
    [self ui:^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;

        [CATransaction begin];
        [CATransaction setValue:(id)kCFBooleanTrue forKey:kCATransactionDisableActions];

        if (outputImage != nil) {
            [strongSelf.heatMap.backgroundLayer setContents:(id)outputImage.CGImage];
        }

        CGColorRef clearColor = [UIColor clearColor].CGColor;
        CGColorRef blackColor = [UIColor blackColor].CGColor;
        CGColorRef dimBlackColor = [[UIColor blackColor] colorWithAlphaComponent:0.2].CGColor;

        for (NNPNodeRenderSnapshot *nodeSnap in nodeSnapshots) {
            if (nodeSnap.shouldUpdateVisibility) {
                if (nodeSnap.isActive) {
                    nodeSnap.shadowLayer.backgroundColor = blackColor;
                    nodeSnap.nodeLayer.borderColor = blackColor;
                    nodeSnap.triangleLayer.fillColor = blackColor;
                } else {
                    nodeSnap.shadowLayer.backgroundColor = clearColor;
                    nodeSnap.nodeLayer.borderColor = dimBlackColor;
                    nodeSnap.triangleLayer.fillColor = dimBlackColor;
                }
            }
            [nodeSnap.nodeLayer setContents:(id)nodeSnap.image.CGImage];
        }

        for (NNPLinkRenderSnapshot *linkSnap in linkSnapshots) {
            linkSnap.curveLayer.lineWidth = linkSnap.lineWidth;
            linkSnap.curveLayer.strokeColor = linkSnap.strokeColor.CGColor;
        }

        [CATransaction commit];
    }];
}


//获取大图
UIImage * bigOutputImage;
int bigOutputImageWidth = 512;
unsigned int * outputBitmap = new unsigned int[bigOutputImageWidth*bigOutputImageWidth];

- (void)generateBigOutputImage{
    bigOutputImage = nil;
    double halfWidth = bigOutputImageWidth/2;
    double localInputs[2] = {0, 0};
    [networkLock lock];
    bool useDiscretize = discretize;
    for(int y = 0; y < bigOutputImageWidth; y++){
        for(int x = 0; x < bigOutputImageWidth; x++){
            localInputs[0] = (x - halfWidth)/halfWidth;
            localInputs[1] = (y - halfWidth)/halfWidth;
            double output = network->forwardProp(localInputs, 2);
            double colorInput = useDiscretize ? (-output >= 0 ? 1.0 : -1.0) : -output;
            outputBitmap[(bigOutputImageWidth-1-y)*bigOutputImageWidth + x] = getColor(colorInput);
        }
        if (y % 8 == 0 || y == bigOutputImageWidth - 1) {
            float progress = (float)(y + 1) / (float)bigOutputImageWidth;
            [self ui:^{
                hud.progress = progress;
            }];
        }
    }
    size_t byteCount = (size_t)bigOutputImageWidth * (size_t)bigOutputImageWidth * 4;
    CFDataRef pixelData = CFDataCreate(kCFAllocatorDefault, (const UInt8 *)outputBitmap, byteCount);
    [networkLock unlock];

    CGDataProviderRef provider = CGDataProviderCreateWithCFData(pixelData);
    CGImageRef imageRef = CGImageCreate(bigOutputImageWidth,
                                        bigOutputImageWidth,
                                        8,
                                        32,
                                        4 * bigOutputImageWidth,
                                        sharedExportRGBColorSpace(),
                                        kCGBitmapByteOrder32Big | kCGImageAlphaNoneSkipLast,
                                        provider,
                                        NULL,
                                        true,
                                        kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CFRelease(pixelData);
    bigOutputImage = [UIImage imageWithCGImage:imageRef];
    CGImageRelease(imageRef);
}
- (IBAction)resetClick:(ResetButton *)sender {
    [self updateDataset];
}

//初始化每个结点的图像层（CALayer）
- (void) initNodeLayer{
    [networkLock lock];
    
    int viewHeight = self.view.frame.size.height;
    if (viewHeight == 320) {
        _spreadView.buttonWidth = 29;
    }
    else {
        _spreadView.buttonWidth = 36;
    }

    int netLayers = network->numLayers;
    CGRect frame = _heatMap.frame;
    if (netLayers > 0 && !network->network[netLayers - 1]->empty()) {
        (*network->network[netLayers - 1])[0]->initNodeLayer(frame);   //将heatmap的frame设置到网络的输出结点
    }
    
    //计算各个坐标
    CGFloat margin = 24;
    CGFloat x = [self nodeStartX];
    // Duo 内屏的右上角有状态栏/灵动岛/通知区域，safeAreaInsets 为 0，
    // 需要额外给顶部预留 80pt，避免热力图和节点被系统 UI 盖住。
    CGFloat topInset = [self duoTopInset];
    CGFloat y = margin + topInset;
    
    CGFloat width = frame.origin.x - x;
    width /= (netLayers > 1 ? netLayers - 1 : 1);    //两个结点的x坐标差
    
    CGFloat height = self.view.bounds.size.height - y - margin;
    height /= 8;   // 固定 8 个槽位，节点数变化不改变布局
    
    CGFloat ndoeWidth = height - 5*screenScale;
    ndoeWidth = ndoeWidth > 50 ? 50 : ndoeWidth;
    frame.size = CGSizeMake(ndoeWidth, ndoeWidth);

    for(int i = 0; i < netLayers - 1; i++){
        int layerNodeCount = (int)network->network[i]->size();
        for(int j = 0; j < layerNodeCount; j++){
            CGFloat nodeY = y + height*j;
            frame.origin = CGPointMake(x + width*i, nodeY);
            Node * node = (*network->network[i])[j];
            node->initNodeLayer(frame);
        }
        //最后一个Node的 frame
        if (i > 0 && _spreadView != nil &&
            (NSUInteger)(i - 1) < _spreadView.addNodeButton.count &&
            (NSUInteger)(i - 1) < _spreadView.subNodeButton.count) {
            AddButton *addButton = [_spreadView.addNodeButton objectAtIndex:(i - 1)];
            addButton.frame = CGRectMake(frame.origin.x, _spreadView.subNodeButtonY + 2 * _spreadView.buttonWidth, frame.size.width, frame.size.height);
            AddButton *subButton = [_spreadView.subNodeButton objectAtIndex:(i - 1)];
            subButton.frame = CGRectMake(frame.origin.x, _spreadView.subNodeButtonY, frame.size.width, frame.size.height);
        }
    }
    
    [networkLock unlock];
    
    [self getHeatData];
    
    [networkLock lock];
    
    //将每个结点的layer，每个连接线的layer都插入到view中
    netLayers = network->numLayers;
    for(int i = 0; i < netLayers - 1; i++){
        int layerNodeCount = (int)network->network[i]->size();
        for(int j = 0; j < layerNodeCount; j++){
            Node * node = (*network->network[i])[j];
            [self.view.layer addSublayer:node->nodeLayer];
            [self.view.layer addSublayer:node->triangleLayer];
            if(netLayers < 5 && i > 0){
                node->updateVisibility();
            }
            [CATransaction begin];
            [CATransaction setValue:(id)kCFBooleanTrue forKey:kCATransactionDisableActions];
            [node->nodeLayer setContents:(id)node->getImage().CGImage];
            [self.view.layer insertSublayer:node->shadowLayer atIndex:0];
            
            for(size_t k = 0; k < node->outputs.size(); k++){
                Link * link = node->outputs[k];
                link->initCurve();
                [self.view.layer insertSublayer:link->curveLayer atIndex:0];
            }
            [CATransaction commit];
        }
    }
    
    [networkLock unlock];
}

//**************************** Train ****************************
bool always = false;
static std::atomic<bool> gTrainLoopRunning(false);
static std::atomic<bool> gTrainTaskPending(false);

static inline bool isTrainingRunning(void) {
    return __atomic_load_n(&always, __ATOMIC_ACQUIRE);
}

static inline void setTrainingRunning(bool running) {
    __atomic_store_n(&always, running, __ATOMIC_RELEASE);
}

NSString * toShow;
NSString * fpsString;
int trainBatch = 1;
int batch = 10;
int epoch = 0;
int lastEpoch = 0;
int speed = 0;
double lastEpochTime = [NSDate date].timeIntervalSince1970;
double trainLoss = 0, testLoss = 0;

- (void)pauseTraining {
    setTrainingRunning(false);
    if ([NSThread isMainThread]) {
        _runButton.isRunButton = YES;
    } else {
        __weak typeof(self) weakSelf = self;
        [self ui:^{
            weakSelf.runButton.isRunButton = YES;
        }];
    }
}

- (void)handleApplicationPauseNotification:(NSNotification *)notification {
    if ([notification.object isKindOfClass:[UIScene class]]) {
        UIWindowScene *currentScene = self.viewIfLoaded.window.windowScene;
        if (currentScene != nil && notification.object != currentScene) {
            return;
        }
    }
    [self pauseTraining];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)onestep{
    [networkLock lock];
    
    double localInputs[2] = {0, 0};
    double loss = 0;
    for (int i = 0; i < testNum; i++) {
        localInputs[0] = testx1[i];
        localInputs[1] = testx2[i];
        double output = network->forwardProp(localInputs, 2);
        loss += 0.5 * pow(output - testy[i], 2);
    }
    testLoss = testNum > 0 ? loss/testNum : 0;
    
    loss = 0;
    int trainEpoch = 0;
    int effectiveBatch = (trainNum > 0 && batch > trainNum) ? trainNum : MAX(1, batch);
    //进行trainBatch轮训练
    for(int n = 0; n < trainBatch; n++){
        for (int i = 0; i < trainNum; i++) {
            localInputs[0] = trainx1[i];
            localInputs[1] = trainx2[i];
            double output = network->forwardProp(localInputs, 2);
            network->backProp(trainy[i]);
            loss += 0.5 * pow(output - trainy[i], 2);
            trainEpoch++;
            if (trainEpoch % effectiveBatch == 0) {
                network->updateWeights(learningRate, regularizationRate);
            }
        }
        // 每轮结束冲刷剩余累计梯度，避免小样本不足一个 batch 时权重不更新
        if (trainNum > 0) {
            network->updateWeights(learningRate, regularizationRate);
        }
    }
    epoch += trainBatch;
    trainLoss = (trainNum > 0 && trainBatch > 0) ? loss/trainNum/trainBatch : 0;
    
    double tmp1 = trainLoss, tmp2 = testLoss;
    [self ui:^{
        [self->_lossView addLoss:tmp1 b:tmp2];
    }];
    
    [networkLock unlock];
    double now = [NSDate date].timeIntervalSince1970;
    double dt = now - lastEpochTime;
    if (!isfinite(dt) || dt <= 1e-4) {
        speed = 0;
    } else {
        double fps = 1.0 / dt;
        if (!isfinite(fps) || fps < 0.0) {
            speed = 0;
        } else if (fps > 10000.0) {
            speed = 10000;
        } else {
            speed = (int)fps;
        }
    }
    lastEpochTime = now;

    [self getHeatData];
    [self updateLabel];
}

- (NSString *)statisticsText {
    NSString *key = self.traitCollection.verticalSizeClass == UIUserInterfaceSizeClassCompact
        ? @"show_loss_compact" : @"show_loss";
    return [NSString stringWithFormat:NSLocalizedString(key, nil), trainLoss, testLoss, epoch];
}

- (void)updateLabel{
    [self ui:^{
        [self->_outputLabel setText:[self statisticsText]];
        [self->_fpsLabel setText:[NSString stringWithFormat:@"fps:%d", speed]];
    }];
}

double lastTrainTime = 0;
int maxfps = 120;
- (void)train{
    bool expected = false;
    if (!gTrainLoopRunning.compare_exchange_strong(expected, true, std::memory_order_acq_rel)) {
        return;
    }
    while(isTrainingRunning()){
        //帧数控制
        double now = [NSDate date].timeIntervalSince1970;
        if(now - lastTrainTime > 1.0/maxfps){
            lastTrainTime = now;
            [self onestep];
        }
        if(!isTrainingRunning()){
            break;
        }
        [NSThread sleepForTimeInterval:0.001];
    }
    gTrainLoopRunning.store(false, std::memory_order_release);
}

- (IBAction)runNN:(RunButton *)sender {
    BOOL shouldRun = sender.isRunButton;
    setTrainingRunning(shouldRun);
    sender.isRunButton = !shouldRun;
    if (shouldRun) {
        lastEpochTime = [NSDate date].timeIntervalSince1970;
        if (!gTrainTaskPending.exchange(true, std::memory_order_acq_rel)) {
            __weak typeof(self) weakSelf = self;
            dispatch_async(trainingQueue(), ^{
                gTrainTaskPending.store(false, std::memory_order_release);
                typeof(self) strongSelf = weakSelf;
                if (!strongSelf || !isTrainingRunning()) {
                    return;
                }
                [strongSelf train];
            });
        }
    }
}

- (void)initSpreadView{
    NSArray *nib = [[NSBundle mainBundle]loadNibNamed:@"SpreadView" owner:self options:nil];
    _spreadView = [nib objectAtIndex:0];
    __weak typeof(self) weakSelf = self;
    
    _spreadView.regenerate = ^{
        [weakSelf resetNetworkShape];
    };
    
    _spreadView.didHide = ^{
        [weakSelf restoreMainUIAfterSpread];
    };
    
    _spreadView.introduce = ^{
        [weakSelf presentGuide];
    };
    
    //增加节点 layerNum:范围为[1,6]的第n隐藏层
    _spreadView.addNode = ^(NSInteger layerNum,NSInteger num){
        typeof(self) strongSelf = weakSelf;
        networkShape[layerNum] += num;
        if(networkShape[layerNum] < 1)networkShape[layerNum] = 1;
        if(networkShape[layerNum] > 8)networkShape[layerNum] = 8;
        [strongSelf reset];
        return NSInteger(networkShape[layerNum]);
    };
    
    //滑条 [0,8];[0,10];[0,29]
    _spreadView.setRatio = ^(NSInteger current){
        ratioOfTrainingData = (current+1.0)/10.0;   // 0.1~0.9
        if(ratioOfTrainingData != lastRatio){
            lastRatio = ratioOfTrainingData;
            [weakSelf updateDataset];
        }
    };
    _spreadView.setNoise = ^(NSInteger current){
        noise = current / 20.0;    //0~50%
        if(noise != lastNoise){
            lastNoise = noise;
            [weakSelf updateDataset];
        }
    };
    _spreadView.setBatchSize = ^(NSInteger current){
        batch = (int)current + 1;
    };
    
    //选择数据
    _spreadView.setCircleData = ^{
        dataset = Circle;
        [weakSelf updateDataset];
    };
    _spreadView.setExclusiveOrData = ^{
        dataset = Xor;
        [weakSelf updateDataset];
    };
    _spreadView.setGaussianData = ^{
        dataset = TwoGaussian;
        [weakSelf updateDataset];
    };
    _spreadView.setSpiralData = ^{
        dataset = Spiral;
        [weakSelf updateDataset];
    };
    _spreadView.setCustomData = ^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (customRawX1.size() >= 2 && dataset != Custom) {
            dataset = Custom;
            [strongSelf.spreadView selectCustomDatasetButton];
            [strongSelf updateDataset];
        } else {
            strongSelf.pendingCustomEditorPresentation = YES;
            [strongSelf.spreadView hide];
        }
    };
    [self refreshCustomDatasetThumbnail];
    
    //下拉菜单
    _spreadView.setLearningRate = ^(NSInteger num){
        double learnForm[] = {0.00001,0.0001,0.001,0.003,0.01,0.03,0.1,0.3,1,3,10};
        learningRate = learnForm[num];
    };
    _spreadView.setActivation = ^(NSInteger num){
        activation = (ActivationFunction)num;
        [weakSelf reset];
    };
    _spreadView.setRegularization = ^(NSInteger num){
        regularization = (RegularizationFunction)num;
        [weakSelf reset];
    };
    _spreadView.setRegularizationRate = ^(NSInteger num){
        double form[] = {0,0.001,0.003,0.01,0.03,0.1,0.3,1,3,10};
        regularizationRate = form[num];
    };

    //增加层数
    _spreadView.addLayer = ^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf pauseTraining];
        
        [networkLock lock];
        int newLayers = (int)strongSelf.spreadView.layers;
        int * oldNetworkShape = networkShape;
        
        networkShape = new int[newLayers];
        networkShape[0] = 2;
        int i = 1;
        for(; i < layers - 1 && i < newLayers - 1; i++){
            networkShape[i] = oldNetworkShape[i];
        }
        int repeatValue = (layers >= 2) ? oldNetworkShape[layers - 2] : 4;
        layers = newLayers;
        for(;i < layers - 1; i++){
            networkShape[i] = repeatValue;
        }
        networkShape[layers - 1] = 1;
        
        delete[] oldNetworkShape;
        
        [networkLock unlock];
        [strongSelf reset];
    };
}

CGFloat screenScale = [UIScreen mainScreen].scale;

- (void)viewDidLoad {
    [super viewDidLoad];
    initColor();
    [self restoreSavedCustomDataset];
    [self initSpreadView];
    [self alignControlButtons];
    [self setupDrawDatasetButton];
    
    // 按钮尺寸统一由 alignControlButtons 设置，避免旧宽度与按钮栈约束冲突。
    [self.view layoutIfNeeded];

    dataset = Circle;
    [self updateDataset];

    UILongPressGestureRecognizer *longpress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longpressAction:)];
    longpress.minimumPressDuration = 0.5;
    [_heatMap addGestureRecognizer:longpress];
    self.lastNodeLayoutSize = self.view.bounds.size;
    self.lastHeatMapLayoutFrame = self.heatMap.frame;
    self.didFinishInitialLayout = YES;

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(handleApplicationPauseNotification:) name:UIApplicationWillResignActiveNotification object:nil];
    [center addObserver:self selector:@selector(handleApplicationPauseNotification:) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [center addObserver:self selector:@selector(handleApplicationPauseNotification:) name:UISceneWillDeactivateNotification object:nil];
    [center addObserver:self selector:@selector(handleApplicationPauseNotification:) name:UISceneDidEnterBackgroundNotification object:nil];

    __weak typeof(self) weakSelf = self;
    [self registerForTraitChanges:@[UITraitHorizontalSizeClass.class, UITraitVerticalSizeClass.class]
                      withHandler:^(__kindof id<UITraitEnvironment> traitEnvironment, UITraitCollection *previousCollection) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf && [strongSelf applyDuoTopInsetIfNeeded]) {
            strongSelf.lastNodeLayoutSize = CGSizeZero;
            [strongSelf.view setNeedsLayout];
        }
    }];
}

MBProgressHUD *hud;

- (void)imageSavedToPhotosAlbum:(UIImage *)image didFinishSavingWithError:(NSError *)error contextInfo:(void *)contextInfo{
    [self ui:^{
        NSString *message = @"";
        if (!error) {
            message = NSLocalizedString(@"save.success", nil);
            UIImage *checkmark = [[UIImage imageNamed:@"Checkmark"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
            UIImageView *imageView = [[UIImageView alloc] initWithImage:checkmark];
            hud.mode = MBProgressHUDModeCustomView;
            hud.customView = imageView;
        } else {
            BOOL isPermissionError = (error.code == 3311 || error.code == -3311 || error.code == 3310 || error.code == -3312);
            message = NSLocalizedString(isPermissionError ? @"save.permission_denied" : @"save.failed", nil);
            hud.mode = MBProgressHUDModeText;
        }
        hud.label.numberOfLines = 0;
        hud.label.text = message;
        [hud hideAnimated:YES afterDelay:1];
    }];
}

- (void)longpressAction:(UILongPressGestureRecognizer *)longpress{
    if(longpress.state == UIGestureRecognizerStateBegan){
        UIAlertController * alert = [UIAlertController alertControllerWithTitle:NSLocalizedString(@"save.title", nil) message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        UIAlertAction * cancel = [UIAlertAction actionWithTitle:NSLocalizedString(@"save.cancel", nil) style:UIAlertActionStyleCancel handler:^(UIAlertAction * _Nonnull action) {
        }];
        UIAlertAction * ok = [UIAlertAction actionWithTitle:NSLocalizedString(@"save.confirm", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
            hud = [MBProgressHUD showHUDAddedTo:self.view animated:YES];
            hud.mode = MBProgressHUDModeAnnularDeterminate;
            hud.label.text = NSLocalizedString(@"save.generating", nil);
            [self xiancheng:^{
                [self generateBigOutputImage];
                UIImageWriteToSavedPhotosAlbum(bigOutputImage, self, @selector(imageSavedToPhotosAlbum:didFinishSavingWithError:contextInfo:), nil);
            }];
        }];
        [alert addAction:cancel];
        [alert addAction:ok];
        UIPopoverPresentationController *popover = alert.popoverPresentationController;
        if (popover != nil) {
            popover.sourceView = self.heatMap;
            popover.sourceRect = self.heatMap.bounds;
        }
        [self presentViewController:alert animated:YES completion:nil];
    }
}
- (IBAction)oneStep:(id)sender {
    if (isTrainingRunning()) {
        [self pauseTraining];
    }
    __weak typeof(self) weakSelf = self;
    dispatch_async(trainingQueue(), ^{
        [weakSelf onestep];
    });
}

bool isShowTestData = false;
- (IBAction)showTestData:(CheckButton *)sender {
    sender.checked = !sender.checked;
    isShowTestData = !isShowTestData;
    if(isShowTestData){
        [_heatMap setTestData:testx1 x2:testx2 y:testy size:testNum];
    }else{
        [_heatMap setData:trainx1 x2:trainx2 y:trainy size:trainNum];
    }
}

- (IBAction)changeDiscretize:(CheckButton *)sender {
    sender.checked = !sender.checked;
    [networkLock lock];
    discretize = !discretize;
    [self buildInputImage];
    [networkLock unlock];
    [self getHeatData];
    
//    [UIView beginAnimations:@"scaleView" context:nil];
//    [UIView setAnimationDuration:0.5];
//    CGAffineTransform transform;
//    if(discretize){
//        transform = CGAffineTransformScale(self.view.transform, 2, 2);
//        transform = CGAffineTransformConcat(CGAffineTransformMakeTranslation(-100, 60), transform);
//    }else{
//        transform = CGAffineTransformScale(self.view.transform, 1, 1);
//        transform = CGAffineTransformConcat(CGAffineTransformMakeTranslation(0, 0), transform);
//    }
//    
//    
//    [_heatMap setTransform:transform];
//    [UIView commitAnimations];
}

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
}

- (void)resetNetworkShape{
    [self pauseTraining];
    
    [networkLock lock];
    int newLayers = 3;
    int * oldNetworkShape = networkShape;
    networkShape = new int[3]{2, 4, 1};
    layers = newLayers;
    delete[] oldNetworkShape;

    dataset = Circle;
    ratioOfTrainingData = 0.5;
    lastRatio = 0.5;
    noise = 0;
    lastNoise = 0;
    batch = 10;
    learningRate = 0.03;
    activation = Tanh;
    regularization = None;
    regularizationRate = 0;
    [networkLock unlock];

    [self updateDataset];
}

NSMutableArray<NSNumber *> *hiddenSubviewStates = nil;

- (void)hideMainUIForSpread {
    if (hiddenSubviewStates != nil) return;
    hiddenSubviewStates = [NSMutableArray array];
    for (UIView *subview in self.view.subviews) {
        [hiddenSubviewStates addObject:@(subview.hidden)];
        if (subview != _heatMap) {
            subview.hidden = YES;
        }
    }
}

- (void)restoreMainUIAfterSpread {
    if (hiddenSubviewStates == nil) return;
    NSArray<UIView *> *subviews = self.view.subviews;
    for (NSUInteger i = 0; i < subviews.count && i < hiddenSubviewStates.count; i++) {
        subviews[i].hidden = [hiddenSubviewStates[i] boolValue];
    }
    hiddenSubviewStates = nil;
    [self initNodeLayer];
    if (self.pendingCustomEditorPresentation) {
        self.pendingCustomEditorPresentation = NO;
        [self presentCustomDatasetEditor];
    }
}

- (void)setupDrawDatasetButton {
    if (self.drawDatasetButton) return;
    UIButton *showTestBtn = nil;
    UIButton *discretizeBtn = nil;
    for (UIView *subview in self.view.subviews) {
        if (![subview isKindOfClass:[UIButton class]]) continue;
        UIButton *button = (UIButton *)subview;
        NSArray<NSString *> *actions = [button actionsForTarget:self forControlEvent:UIControlEventTouchUpInside];
        if ([actions containsObject:@"showTestData:"]) {
            showTestBtn = button;
        } else if ([actions containsObject:@"changeDiscretize:"]) {
            discretizeBtn = button;
        }
    }
    if (!showTestBtn || !discretizeBtn) return;

    // 仅解除 showTestBtn.trailing 与 heatMap 的绑定，保留两个复选框之间的等右/等左约束
    NSMutableArray<NSLayoutConstraint *> *obsolete = [NSMutableArray array];
    for (NSLayoutConstraint *constraint in self.view.constraints) {
        BOOL matchesForward = (constraint.firstItem == showTestBtn && constraint.firstAttribute == NSLayoutAttributeTrailing && constraint.secondItem == self.heatMap);
        BOOL matchesReverse = (constraint.secondItem == showTestBtn && constraint.secondAttribute == NSLayoutAttributeTrailing && constraint.firstItem == self.heatMap);
        if (matchesForward || matchesReverse) {
            [obsolete addObject:constraint];
        }
    }
    [NSLayoutConstraint deactivateConstraints:obsolete];

    // 保障英文 "Show Test Data" 与粗体字号在 120pt 宽度内完整显示不裁切
    for (UIButton *checkbox in @[showTestBtn, discretizeBtn]) {
        checkbox.titleLabel.adjustsFontSizeToFitWidth = YES;
        checkbox.titleLabel.minimumScaleFactor = 0.82;
        checkbox.titleLabel.lineBreakMode = NSLineBreakByClipping;
    }

    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold];
    UIImage *icon = [UIImage systemImageNamed:@"hand.draw" withConfiguration:config];
    if (!icon) {
        icon = [UIImage systemImageNamed:@"scribble.variable" withConfiguration:config];
    }
    [button setImage:icon forState:UIControlStateNormal];
    button.layer.cornerRadius = 18;
    button.layer.shadowColor = [UIColor blackColor].CGColor;
    button.layer.shadowOpacity = 0.14;
    button.layer.shadowRadius = 2.5;
    button.layer.shadowOffset = CGSizeMake(0, 1);
    button.accessibilityIdentifier = @"drawDatasetButton";
    button.accessibilityLabel = NSLocalizedString(@"draw.entry_label", nil);
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [button addTarget:self action:@selector(presentCustomDatasetEditor) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:button];
    self.drawDatasetButton = button;

    UILayoutGuide *checkboxBand = [[UILayoutGuide alloc] init];
    [self.view addLayoutGuide:checkboxBand];
    [NSLayoutConstraint activateConstraints:@[
        [checkboxBand.topAnchor constraintEqualToAnchor:showTestBtn.topAnchor],
        [checkboxBand.bottomAnchor constraintEqualToAnchor:discretizeBtn.bottomAnchor],
        [button.widthAnchor constraintEqualToConstant:36],
        [button.heightAnchor constraintEqualToConstant:36],
        [button.trailingAnchor constraintEqualToAnchor:self.heatMap.trailingAnchor],
        [button.centerYAnchor constraintEqualToAnchor:checkboxBand.centerYAnchor],
        [showTestBtn.trailingAnchor constraintEqualToAnchor:button.leadingAnchor constant:-4],
    ]];
    [self updateDrawDatasetButtonStyle];
}

- (void)updateDrawDatasetButtonStyle {
    if (!self.drawDatasetButton) return;
    UIColor *activeBlue = [UIColor colorWithRed:8/256.0 green:119/256.0 blue:189/256.0 alpha:1.0];
    UIColor *accentDark = [UIColor colorWithRed:24/255.0 green:61/255.0 blue:78/255.0 alpha:1.0];
    if (self.isCustomDatasetActive) {
        self.drawDatasetButton.backgroundColor = [activeBlue colorWithAlphaComponent:0.10];
        self.drawDatasetButton.tintColor = activeBlue;
        self.drawDatasetButton.layer.borderColor = activeBlue.CGColor;
        self.drawDatasetButton.layer.borderWidth = 1.6;
    } else {
        self.drawDatasetButton.backgroundColor = [UIColor whiteColor];
        self.drawDatasetButton.tintColor = accentDark;
        self.drawDatasetButton.layer.borderColor = [[UIColor blackColor] colorWithAlphaComponent:0.22].CGColor;
        self.drawDatasetButton.layer.borderWidth = 1.2;
    }
}

- (void)restoreSavedCustomDataset {
    NSDictionary<NSString *, NSArray<NSNumber *> *> *saved = [CustomDatasetHelper loadSavedPoints];
    if (!saved) return;
    NSArray<NSNumber *> *sx1 = saved[@"x1"];
    NSArray<NSNumber *> *sx2 = saved[@"x2"];
    NSArray<NSNumber *> *sy = saved[@"y"];
    if (!sx1 || !sx2 || !sy || sx1.count != sx2.count || sx1.count != sy.count || sx1.count < 2) {
        return;
    }
    customRawX1.clear();
    customRawX2.clear();
    customRawY.clear();
    NSUInteger count = MIN(sx1.count, (NSUInteger)CustomDatasetHelper.maxPointCount);
    for (NSUInteger i = 0; i < count; i++) {
        customRawX1.push_back(clampCoord(sx1[i].doubleValue));
        customRawX2.push_back(clampCoord(sx2[i].doubleValue));
        customRawY.push_back(sy[i].doubleValue > 0 ? 1.0 : -1.0);
    }
}

- (void)refreshCustomDatasetThumbnail {
    NSMutableArray<NSNumber *> *nx1 = [NSMutableArray arrayWithCapacity:customRawX1.size()];
    NSMutableArray<NSNumber *> *nx2 = [NSMutableArray arrayWithCapacity:customRawX2.size()];
    NSMutableArray<NSNumber *> *ny = [NSMutableArray arrayWithCapacity:customRawY.size()];
    for (size_t i = 0; i < customRawX1.size(); i++) {
        [nx1 addObject:@(customRawX1[i])];
        [nx2 addObject:@(customRawX2[i])];
        [ny addObject:@(customRawY[i])];
    }
    UIImage *thumb = [CustomDatasetHelper renderThumbnailWithX1:nx1 x2:nx2 y:ny size:200];
    [_spreadView updateCustomDatasetThumbnail:thumb];
}

- (void)presentCustomDatasetEditor {
    if (self.presentedViewController != nil) {
        return;
    }
    if (isTrainingRunning()) {
        [self pauseTraining];
    }
    NSMutableArray<NSNumber *> *nx1 = [NSMutableArray arrayWithCapacity:customRawX1.size()];
    NSMutableArray<NSNumber *> *nx2 = [NSMutableArray arrayWithCapacity:customRawX2.size()];
    NSMutableArray<NSNumber *> *ny = [NSMutableArray arrayWithCapacity:customRawY.size()];
    for (size_t i = 0; i < customRawX1.size(); i++) {
        [nx1 addObject:@(customRawX1[i])];
        [nx2 addObject:@(customRawX2[i])];
        [ny addObject:@(customRawY[i])];
    }
    __weak typeof(self) weakSelf = self;
    UINavigationController *editor = [CustomDatasetViewController makeNavigationControllerWithInitialX1:nx1 initialX2:nx2 initialY:ny onApply:^(NSArray<NSNumber *> *x1, NSArray<NSNumber *> *x2, NSArray<NSNumber *> *y, BOOL autoTrain) {
        [weakSelf applyCustomDatasetWithX1:x1 x2:x2 y:y autoTrain:autoTrain];
    }];
    [self presentViewController:editor animated:YES completion:nil];
}

- (void)applyCustomDatasetWithX1:(NSArray<NSNumber *> *)x1
                              x2:(NSArray<NSNumber *> *)x2
                               y:(NSArray<NSNumber *> *)y
                       autoTrain:(BOOL)autoTrain {
    if (x1.count < 2 || x1.count != x2.count || x1.count != y.count) {
        return;
    }
    [networkLock lock];
    customRawX1.clear();
    customRawX2.clear();
    customRawY.clear();
    NSUInteger count = MIN(x1.count, (NSUInteger)MAX_DATA_NUM);
    for (NSUInteger i = 0; i < count; i++) {
        double vx1 = x1[i].doubleValue;
        double vx2 = x2[i].doubleValue;
        double vy = y[i].doubleValue;
        if (!isfinite(vx1) || !isfinite(vx2) || !isfinite(vy)) continue;
        customRawX1.push_back(clampCoord(vx1));
        customRawX2.push_back(clampCoord(vx2));
        customRawY.push_back(vy > 0 ? 1.0 : -1.0);
    }
    [networkLock unlock];
    
    if (customRawX1.size() < 2) {
        return;
    }
    
    [CustomDatasetHelper savePointsWithX1:x1 x2:x2 y:y];
    [self refreshCustomDatasetThumbnail];
    [_spreadView selectCustomDatasetButton];
    dataset = Custom;
    [self updateDataset];
    
    if (autoTrain) {
        [self runNN:_runButton];
    }
}

+ (NSDictionary<NSString *, NSNumber *> *)verifyCustomDatasetLearningForX1:(NSArray<NSNumber *> *)x1
                                                                        x2:(NSArray<NSNumber *> *)x2
                                                                         y:(NSArray<NSNumber *> *)y
                                                                    epochs:(NSInteger)epochs {
    int count = (int)MIN(MIN(x1.count, x2.count), y.count);
    if (count < 2 || epochs < 1) {
        return @{@"initialLoss": @0, @"finalLoss": @0, @"accuracy": @0};
    }
    int shape[3] = {2, 6, 1};
    Network *net = new Network(shape, 3, Tanh, None);
    double sample[2] = {0, 0};
    auto evalLossAndAcc = [&](double &outAcc) -> double {
        double totalLoss = 0;
        int correct = 0;
        for (int i = 0; i < count; i++) {
            sample[0] = x1[i].doubleValue;
            sample[1] = x2[i].doubleValue;
            double target = y[i].doubleValue > 0 ? 1.0 : -1.0;
            double out = net->forwardProp(sample, 2);
            totalLoss += 0.5 * pow(out - target, 2);
            if ((out >= 0 ? 1.0 : -1.0) == target) correct++;
        }
        outAcc = (double)correct / (double)count;
        return totalLoss / (double)count;
    };
    double initAcc = 0;
    double initialLoss = evalLossAndAcc(initAcc);
    int effectiveBatch = MIN(10, count);
    double lr = 0.08;
    int stepCount = 0;
    for (NSInteger ep = 0; ep < epochs; ep++) {
        for (int i = 0; i < count; i++) {
            sample[0] = x1[i].doubleValue;
            sample[1] = x2[i].doubleValue;
            double target = y[i].doubleValue > 0 ? 1.0 : -1.0;
            net->forwardProp(sample, 2);
            net->backProp(target);
            stepCount++;
            if (stepCount % effectiveBatch == 0) {
                net->updateWeights(lr, 0.0);
            }
        }
        net->updateWeights(lr, 0.0);
    }
    double finalAcc = 0;
    double finalLoss = evalLossAndAcc(finalAcc);
    delete net;
    return @{@"initialLoss": @(initialLoss), @"finalLoss": @(finalLoss), @"accuracy": @(finalAcc)};
}

- (CGFloat)nodeStartX {
    // 正常边距与系统安全区取较大者，不把两份留白叠加，也不按机型尺寸判断。
    return MAX(25, self.view.safeAreaInsets.left);
}

- (void)alignControlButtons {
    if (self.controlStack) return;
    NSArray<UIButton *> *buttons = @[self.resetButton, self.runButton, self.oneStepButton, self.accelerateButton, self.configureButton];
    NSMutableArray<NSLayoutConstraint *> *obsolete = [NSMutableArray array];
    for (NSLayoutConstraint *constraint in self.view.constraints) {
        BOOL involves = NO;
        for (UIButton *button in buttons) {
            if (constraint.firstItem == button || constraint.secondItem == button) {
                involves = YES;
                break;
            }
        }
        if (constraint.firstItem == self.speedUpLabel || constraint.secondItem == self.speedUpLabel) {
            involves = YES;
        }
        if (involves) [obsolete addObject:constraint];
    }
    [NSLayoutConstraint deactivateConstraints:obsolete];

    NSMutableArray<UIView *> *arranged = [NSMutableArray array];
    for (UIButton *button in buttons) {
        if (!button) continue;
        [button.widthAnchor constraintEqualToConstant:40].active = YES;
        [button.heightAnchor constraintEqualToConstant:40].active = YES;
        [arranged addObject:button];
    }
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:arranged];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentLeading;
    stack.spacing = 8;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    self.controlStack = stack;

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    NSLayoutConstraint *preferredLeading = [stack.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24];
    preferredLeading.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        preferredLeading,
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-12],
    ]];
    if (self.speedUpLabel) {
        self.speedUpLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:self.speedUpLabel];
        [NSLayoutConstraint activateConstraints:@[
            [self.speedUpLabel.leadingAnchor constraintEqualToAnchor:self.accelerateButton.trailingAnchor constant:6],
            [self.speedUpLabel.centerYAnchor constraintEqualToAnchor:self.accelerateButton.centerYAnchor],
        ]];
    }
}


- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return [AppDelegate supportedOrientationsForWindowScene:self.viewIfLoaded.window.windowScene];
}

- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation {
    UIInterfaceOrientation current = self.viewIfLoaded.window.windowScene.interfaceOrientation;
    if (current != UIInterfaceOrientationUnknown &&
        ([self supportedInterfaceOrientations] & (1 << current))) {
        return current;
    }
    return UIInterfaceOrientationLandscapeRight;
}

- (void)viewIsAppearing:(BOOL)animated {
    [super viewIsAppearing:animated];
    [self setNeedsUpdateOfSupportedInterfaceOrientations];
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    // 180° 翻转可能不改变窗口尺寸，必须在约束完成后重排节点与连线。
    self.lastNodeLayoutSize = CGSizeZero;
    [self.view setNeedsLayout];
}

// Duo 内屏横屏时窗口约 951×669，safeAreaInsets 仍为 0；折叠外屏约 678×466。
// 折叠时 view.bounds 可能仍是内屏尺寸，所以不能用 view 高度判断。
// 用 size class 区分：内屏 regular/regular，折叠外屏 compact/compact。
// 内屏右上角的状态栏、灵动岛、通知横幅、定位/录制指示不在安全区内，
// 预留 80pt 作为系统浮层高度；折叠外屏继续只用 safeAreaInsets（左 84 / 下 34）。
- (BOOL)isDuoInnerScreen {
    if ([UIDevice currentDevice].userInterfaceIdiom != UIUserInterfaceIdiomPhone) {
        return NO;
    }
    return self.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassRegular &&
           self.traitCollection.verticalSizeClass == UIUserInterfaceSizeClassRegular;
}

- (CGFloat)duoTopInset {
    return [self isDuoInnerScreen] ? 80 : 0;
}

- (NSLayoutConstraint *)heatMapTopConstraint {
    for (NSLayoutConstraint *constraint in self.view.constraints) {
        if (constraint.firstItem == self.heatMap &&
            constraint.firstAttribute == NSLayoutAttributeTop) {
            return constraint;
        }
    }
    return nil;
}

- (BOOL)applyDuoTopInsetIfNeeded {
    NSLayoutConstraint *topConstraint = [self heatMapTopConstraint];
    if (topConstraint == nil) {
        return NO;
    }
    self.outputLabel.text = [self statisticsText];
    CGFloat textHeight = [self.outputLabel sizeThatFits:CGSizeMake(160, CGFLOAT_MAX)].height;
    // 热图160、两复选框与间距64、文字、曲线间距8、最小曲线48、底边距12。
    // 按真实可用高度上移右侧面板，不通过压没文字或曲线来消除约束冲突。
    CGFloat requiredHeight = 160 + 64 + ceil(textHeight) + 8 + 48 + 12;
    CGFloat availableHeight = self.view.safeAreaLayoutGuide.layoutFrame.size.height;
    CGFloat target = MAX(24, MIN(108 + [self duoTopInset], availableHeight - requiredHeight));
    if (fabs(topConstraint.constant - target) < 0.5) {
        return NO;
    }
    topConstraint.constant = target;
    return YES;
}

+ (NSDictionary<NSString *, NSNumber *> *)verifyRegularizationDeltaForRate:(double)rate {
    int shape[2] = {1, 1};
    double testInputs[1] = {1.0};
    double lr = 0.1;
    double initWeight = 2.0;
    NSArray<NSNumber *> *modes = @[@(None), @(L1), @(L2)];
    NSArray<NSString *> *keys = @[@"none", @"l1", @"l2"];
    NSMutableDictionary<NSString *, NSNumber *> *deltas = [NSMutableDictionary dictionary];
    for (NSUInteger idx = 0; idx < modes.count; idx++) {
        RegularizationFunction mode = (RegularizationFunction)modes[idx].intValue;
        Network *net = new Network(shape, 2, Linear, mode);
        Link *link = (*net->network[1])[0]->inputLinks[0];
        link->weight = initWeight;
        link->accErrorDer = 0.0;
        link->numAccumulatedDers = 1;
        net->forwardProp(testInputs, 1);
        net->updateWeights(lr, rate);
        deltas[keys[idx]] = @(initWeight - link->weight);
        delete net;
    }
    return deltas;
}

#if DEBUG
// 仅在截图测试显式传参时启用；Release 不含方向测试入口或诊断文件写入。
static NSTimer *layoutReviewTimer;
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (![NSProcessInfo.processInfo.arguments containsObject:@"-NNPReviewOrientation"]) return;
    NSInteger orientation = [NSUserDefaults.standardUserDefaults integerForKey:@"NNPReviewOrientation"];
    if (orientation != UIInterfaceOrientationPortrait &&
        orientation != UIInterfaceOrientationLandscapeLeft &&
        orientation != UIInterfaceOrientationLandscapeRight) return;
    self.runButton.accessibilityIdentifier = @"reviewRun";
    self.resetButton.accessibilityIdentifier = @"reviewReset";
    self.oneStepButton.accessibilityIdentifier = @"reviewStep";
    self.accelerateButton.accessibilityIdentifier = @"reviewSpeed";
    self.speedUpLabel.accessibilityIdentifier = @"reviewSpeedLabel";
    self.configureButton.accessibilityIdentifier = @"reviewConfigure";
    self.fpsLabel.accessibilityIdentifier = @"reviewFPS";
    self.spreadView.setCircleButton.accessibilityIdentifier = @"reviewCircle";
    self.spreadView.setExclusiveOrButton.accessibilityIdentifier = @"reviewXor";
    self.spreadView.addLayerButton.accessibilityIdentifier = @"reviewAddLayer";
    self.spreadView.subLayerButton.accessibilityIdentifier = @"reviewSubLayer";
    [layoutReviewTimer invalidate];
    __weak typeof(self) weakSelf = self;
    layoutReviewTimer = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *timer) {
        if (!weakSelf) { [timer invalidate]; return; }
        [weakSelf writeLayoutReview];
    }];
    UIWindowSceneGeometryPreferencesIOS *preferences = [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:(1UL << orientation)];
    [self.view.window.windowScene requestGeometryUpdateWithPreferences:preferences errorHandler:^(NSError *error) {
        NSLog(@"REVIEW_GEOMETRY_ERROR %@", error);
    }];
}

- (void)writeLayoutReview {
    UIWindowScene *scene = self.view.window.windowScene;
    if (!scene) return;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGRect heat = self.heatMap.frame;
    CGSize screenPixels = scene.screen.nativeBounds.size;
    NSDictionary *info = @{@"orientation": @(scene.effectiveGeometry.interfaceOrientation),
        @"width": @(self.view.bounds.size.width), @"height": @(self.view.bounds.size.height),
        @"windowWidth": @(self.view.window.bounds.size.width), @"windowHeight": @(self.view.window.bounds.size.height),
        @"horizontal": @(scene.traitCollection.horizontalSizeClass), @"vertical": @(scene.traitCollection.verticalSizeClass),
        @"left": @(safe.left), @"right": @(safe.right), @"top": @(safe.top), @"bottom": @(safe.bottom),
        @"heatX": @(heat.origin.x), @"heatY": @(heat.origin.y), @"heatWidth": @(heat.size.width), @"heatHeight": @(heat.size.height),
        @"nodeX": @([self nodeStartX]), @"buttonX": @(self.controlStack.frame.origin.x),
        @"statisticsHeight": @(self.outputLabel.bounds.size.height),
        @"statisticsRequiredHeight": @([self.outputLabel sizeThatFits:CGSizeMake(self.outputLabel.bounds.size.width, CGFLOAT_MAX)].height),
        @"lossHeight": @(self.lossView.bounds.size.height), @"lossBottom": @(CGRectGetMaxY(self.lossView.frame)),
        @"mask": @([self supportedInterfaceOrientations]), @"screenPixelWidth": @(screenPixels.width),
        @"screenPixelHeight": @(screenPixels.height), @"scale": @(scene.screen.scale),
        @"epoch": @(epoch), @"training": @(always), @"speedUp": @(isSpeedUp),
        @"settingsVisible": @(self.spreadView.superview != nil), @"dataset": @((int)dataset), @"layers": @(layers)};
    [info writeToFile:[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/layout-review.plist"] atomically:YES];
}
#endif

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if ([self applyDuoTopInsetIfNeeded]) {
        self.lastNodeLayoutSize = CGSizeZero;
        [self.view setNeedsLayout];
        return;
    }
    if (!self.didFinishInitialLayout) return;
    CGSize size = self.view.bounds.size;
    if (!CGSizeEqualToSize(size, self.lastNodeLayoutSize) ||
        !CGRectEqualToRect(self.heatMap.frame, self.lastHeatMapLayoutFrame)) {
        self.lastNodeLayoutSize = size;
        self.lastHeatMapLayoutFrame = self.heatMap.frame;
        [self initNodeLayer];
    }
}

- (void)presentGuide {
    if (self.presentedViewController != nil) {
        return;
    }
    UINavigationController *guide = [GuideViewController makeNavigationController];
    [self presentViewController:guide animated:YES completion:nil];
}

- (IBAction)createSpread:(ConfigureButton *)sender {
    CABasicAnimation *rotateAnimation = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    [rotateAnimation setFromValue:[NSNumber numberWithDouble:0.0]];
    [rotateAnimation setToValue:[NSNumber numberWithDouble:M_PI/2]];
    [rotateAnimation setDuration:0.2];
    [sender.layer addAnimation:rotateAnimation forKey:@"configureButtonRotate"];
    if (UIWindow *window = self.view.window) {
        [self hideMainUIForSpread];
        [_spreadView showInView:window];
    }
}


@end
