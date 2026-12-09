#include <linux/module.h>
#include <linux/platform_device.h>
#include <sound/pcm_params.h>
#include <sound/soc.h>

/* The codec clock output follows i2s_pre on RK3288. Set the I2S source first. */
static int k518_hw_params(struct snd_pcm_substream *stream,
                          struct snd_pcm_hw_params *params)
{
    struct snd_soc_pcm_runtime *rtd = asoc_substream_to_rtd(stream);
    unsigned int mclk = params_rate(params) % 11025 == 0 ? 11289600 : 12288000;
    int ret = snd_soc_dai_set_sysclk(asoc_rtd_to_cpu(rtd, 0), 0, mclk, SND_SOC_CLOCK_OUT);
    if (ret)
        return ret;
    return snd_soc_dai_set_sysclk(asoc_rtd_to_codec(rtd, 0), 0, mclk, SND_SOC_CLOCK_IN);
}

static const struct snd_soc_ops analog_ops = { .hw_params = k518_hw_params };
SND_SOC_DAILINK_DEFS(analog,
    DAILINK_COMP_ARRAY(COMP_CPU("ff890000.i2s")),
    DAILINK_COMP_ARRAY(COMP_CODEC("ES8323.2-0010", "ES8323.2-0010")),
    DAILINK_COMP_ARRAY(COMP_PLATFORM("ff890000.i2s")));

static struct snd_soc_dai_link link = {
    .name = "K518 analog",
    .stream_name = "K518 analog",
    .dai_fmt = SND_SOC_DAIFMT_I2S | SND_SOC_DAIFMT_NB_NF | SND_SOC_DAIFMT_CBS_CFS,
    .ops = &analog_ops,
    SND_SOC_DAILINK_REG(analog),
};
static struct snd_soc_card card = {
    .name = "rkhdmianalogsnd",
    .owner = THIS_MODULE,
    .dai_link = &link,
    .num_links = 1,
};

static int k518_probe(struct platform_device *pdev)
{
    card.dev = &pdev->dev;
    return devm_snd_soc_register_card(&pdev->dev, &card);
}
static struct platform_driver driver = {
    .probe = k518_probe,
    .driver = { .name = "k518-analog", .pm = &snd_soc_pm_ops },
};
static struct platform_device *board;
static int __init k518_start(void)
{
    int ret = platform_driver_register(&driver);
    if (ret)
        return ret;
    board = platform_device_register_simple("k518-analog", -1, NULL, 0);
    if (IS_ERR(board)) {
        platform_driver_unregister(&driver);
        return PTR_ERR(board);
    }
    return 0;
}
static void __exit k518_stop(void)
{
    platform_device_unregister(board);
    platform_driver_unregister(&driver);
}
module_init(k518_start);
module_exit(k518_stop);
MODULE_LICENSE("GPL");
